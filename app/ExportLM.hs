-- Export a character LM checkpoint using the training loader, then verify the
-- temporary GGUF with the production CPU decoder before publishing it.
module ExportLM where

import Control.Exception (bracket, onException)
import Control.Monad (unless, when)
import Data.Char (chr)
import Data.IORef
import Data.List (isSuffixOf, sort)
import Data.Word (Word8, Word32, Word64)
import Foreign.Marshal.Array (withArray, peekArray)
import Foreign.Storable (sizeOf)
import System.Directory (canonicalizePath, removeFile, renameFile)
import System.Environment (getArgs)
import System.FilePath (takeDirectory)
import System.IO (openBinaryTempFile, hClose, hPutBuf, hTell)
import qualified TrainLM as LM
import MicroTensor.Training
import MicroTensor.Transformer
import qualified Backend.TransformerCPU as CPU
import GGUF.Backend (ComputeMode(FloatActivation))
import GGUF.Mapped (withMappedModel)
import GGUF.Operations (withBufferPtr)
import GGUF.Reader
import GGUF.Tokenizer (utf8Bytes, withTokenizer, encode)
import Runtime.Session (prefill, decodeToken)

-- Only extract the variable fields needed to reconstruct the original tag.
-- restoreCheckpoint verifies the full tag, schemas, state, EOF and checksum.
readTag path = withReader path $ \r -> do
    magic <- readBytes r 8
    skipBytes r 8
    size <- fmap toInteger (readU64 r)
    unless (magic == utf8Bytes "MTTRN01\0" && size <= fileSize r-32)
        (error "invalid checkpoint header")
    let readTagBytes 0 _ = error "unterminated checkpoint tag"
        readTagBytes n acc = do
            b <- readU8 r
            if b == 34 then return (reverse acc)
            else readTagBytes (n-1) (chr (fromIntegral b):acc)
    quote <- readU8 r
    unless (quote == 34 && size > 1) (error "invalid checkpoint tag")
    tag <- readTagBytes (size-1) []
    case dropWhile (/='}') tag of
        '}':',':rest -> case reads ('(':rest) of
            [((seed,info@[v,_,_,_],codes),"")] -> do
                let sorted = sort codes
                    valid x = x >= 0 && x <= 0x10ffff && (x < 0xd800 || x > 0xdfff)
                unless (v >= 2 && v == fromIntegral (length codes) && all valid codes &&
                        and (zipWith (<) sorted (tail sorted)) && toInteger v*32*4 <= fileSize r)
                    (error "invalid character vocabulary")
                case [(batch,cfg) | (name,(batch,cfg)) <- LM.presets (length codes),
                                    tag == LM.checkpointTag name cfg seed info codes] of
                    [(batch,cfg)] -> do
                        let (fields,program) = LM.setup batch cfg
                        return (cfg,fields,program,tag,map (chr . fromIntegral) codes)
                    _ -> error "unsupported LM configuration"
            _ -> error "invalid character LM metadata"
        _ -> error "expected character LM checkpoint"

snapshot path = do
    (cfg,fields,program,tag,alphabet) <- readTag path
    result <- withSession program (LM.require (initialize cfg 0)) $ \s -> do
        stepNo <- restoreCheckpoint s path tag
        LM.require stepNo `seq` parameters s
    return (cfg,fields,LM.require result,alphabet)

-- Native training checkpoints require little-endian FP32. GGUF dimensions
-- run from contiguous to outermost, so the payload stays in original order.
writeGGUF h c fields weights alphabet = do
    let put xs = withArray xs $ \p -> hPutBuf h p (length xs * sizeOf (head xs))
        u32 n = put [fromIntegral n :: Word32]
        u64 n = put [fromIntegral n :: Word64]
        string s = let bs = utf8Bytes s in u64 (length bs) >> put bs
        item key ty value = string key >> u32 ty >> value
        text key s = item key 8 (string s)
        dim key f = item ("llama." ++ key) 4 (u32 (f c))
        metadata =
            [ text "general.architecture" "llama"
            , dim "embedding_length" modelDim, dim "feed_forward_length" hiddenDim
            , dim "block_count" layerCount, dim "attention.head_count" queryHeads
            , dim "attention.head_count_kv" kvHeads, dim "context_length" contextLength
            , item "llama.attention.layer_norm_rms_epsilon" 6 (put [normEps c])
            , item "llama.rope.freq_base" 6 (put [ropeBase c])
            , text "tokenizer.ggml.model" "microtensor-char"
            , item "tokenizer.ggml.tokens" 9 (u32 8 >> u64 (length alphabet) >> mapM_ (string . (:[])) alphabet)
            ]
        padding n = (-n) `mod` 32
        pad n = when (padding n > 0) (put (replicate (padding n) (0::Word8)))
        sizes = [4*product dims | (_,dims) <- fields]
        offsets = scanl (\off n -> off+n+padding n) 0 sizes
        descriptor ((name,dims),off) = do
            string name
            u32 (length dims)
            mapM_ u64 (reverse dims)
            u32 0
            u64 off
    put (utf8Bytes "GGUF")
    u32 3
    u64 (length fields)
    u64 (length metadata)
    sequence_ metadata
    mapM_ descriptor (zip fields offsets)
    pos <- hTell h
    pad (fromIntegral (pos `mod` 32))
    mapM_ (\((_,values),n) -> put values >> pad n) (zip weights sizes)

verify file cfg fields weights alphabet = withMappedModel file $ \m -> do
    withTokenizer m $ \tok -> do
        ids <- encode tok alphabet
        unless (ids == [0..toInteger (length alphabet)-1]) (error "character ID mismatch")
    let n = contextLength cfg
        v = vocabSize cfg
        ids = [toInteger ((i+1) `mod` v) | i <- [0..n-1]]
        logits get = transformer cfg get (get "tokens")
    ref <- forward fields [("tokens",[1,n])] logits weights [("tokens",map fromInteger ids)]
    let (dims,expected) = LM.require ref
    rows <- newIORef []
    let trace name count buf = when ("_logits" `isSuffixOf` name) $ do
            unless (count == toInteger v) (error "invalid logits width")
            row <- withBufferPtr buf (peekArray v)
            modifyIORef' rows (row:)
    CPU.withSession (const (return ())) FloatActivation CPU.StrictPrecision False m (toInteger n) trace $ \s -> do
        let (prompt,rest) = splitAt (n `div` 2) ids
        prefill s prompt
        mapM_ (decodeToken s) rest
    actual <- fmap (concat . reverse) (readIORef rows)
    let errors = zipWith (\a b -> abs (a-b)) actual expected
    unless (dims == [1,n,v] && length errors == n*v && length actual == n*v && all (<1e-4) errors)
        (error "training and decoder logits disagree")
    putStrLn ("positions=" ++ show n ++ " logits=" ++ show (length errors) ++ " max_abs=" ++ show (maximum errors))

exportModel source dest = do
    a <- canonicalizePath source
    b <- canonicalizePath dest
    unless (a /= b) (error "checkpoint and output must differ")
    (cfg,fields,weights,alphabet) <- snapshot source
    (tmp,h) <- openBinaryTempFile (takeDirectory dest) "export.tmp"
    let publish = do
            bracket (return h) hClose $ \out -> writeGGUF out cfg fields weights alphabet
            verify tmp cfg fields weights alphabet
            renameFile tmp dest
    publish `onException` removeFile tmp
    putStrLn ("exported=" ++ dest)

main = do
    args <- getArgs
    case args of
        [source,dest] -> exportModel source dest
        _ -> error "usage: export-lm CHECKPOINT OUTPUT.gguf"
