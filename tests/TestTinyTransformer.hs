module TestTinyTransformer (run) where

import Control.Exception (bracket)
import Data.Word (Word8)
import Foreign.Marshal.Array (mallocArray,peekArray)
import Foreign.Marshal.Alloc (free)
import System.Directory (removeFile)
import System.IO (openBinaryTempFile,openBinaryFile,IOMode(ReadMode),hClose,hGetBuf,hFileSize)
import Control.Monad (unless, replicateM)
import qualified CPU
import qualified Tensor as T
import qualified Llama as L
import MicroTensor.NN (crossEntropy)
import MicroTensor.Transformer
import MicroTensor.Training

ok (Right x) = x
ok (Left e) = error e
reject (Left _) = return ()
reject _ = error "invalid Transformer accepted"

cfg = Config 8 12 2 2 1 7 4 1e-5 10000
ps = ok (schema cfg)
ws = ok (initialize cfg 42)
xs = [("tokens",[2,4])]
inputs = xs ++ [("labels",[2,4,7])]
ids = [0,1,0,2,3,4,5,6]
tokens = [("tokens",map fromIntegral ids)]
batch = ("labels",[if i == j then 1 else 0 | i <- [1,0,2,3,4,5,6,0],j <- [0..6]]):tokens

logits :: Model
logits get = transformer cfg get (get "tokens")
loss :: Loss
loss get = crossEntropy (logits get) (get "labels")

-- Independent rank-2 Llama graph with the original one-hot lookup.
reference weights sequenceIds = CPU.runCPU $ do
    let load name = case (lookup name ps,lookup name weights) of
            (Just dims,Just values) -> T.input dims values
            _ -> T.failGraph name
        layer i = do
            let w name = load ("blk." ++ show i ++ "." ++ name ++ ".weight")
            L.LayerWeights <$> w "attn_norm" <*> w "attn_q" <*> w "attn_k"
                <*> w "attn_v" <*> w "attn_output" <*> w "ffn_norm"
                <*> w "ffn_gate" <*> w "ffn_down" <*> w "ffn_up"
    table <- load "token_embd.weight"
    layers <- mapM layer [0..layerCount cfg-1]
    norm <- load "output_norm.weight"
    L.forward cfg (L.ModelWeights table layers norm table) sequenceIds

parity weights = do
    result <- forward ps xs logits weights tokens
    refs <- mapM (reference weights) [take 4 ids,drop 4 ids]
    let (dims,actual) = ok result
        expected = concatMap ok refs
        errors = zipWith (\a b -> abs (a-b)) actual expected
    unless (dims == [2,4,7] && length errors == 56 && all (<1e-5) errors)
        (error ("Transformer logits " ++ show errors))
    putStrLn ("Tiny Transformer logits max_abs=" ++ show (maximum errors))

run = do
    reject (schema cfg {queryHeads=3})
    reject (initialize cfg {layerCount=0} 42)
    reject (schema cfg {normEps=0/0})
    reject (schema cfg {vocabSize=16777217})
    forward ps [("tokens",[1,5])] logits ws [("tokens",replicate 5 0)] >>= reject
    unless (length ps == 20 && lookup "output.weight" ps == Nothing &&
            lookup "blk.1.ffn_down.weight" ps == Just [8,12] &&
            lookup "blk.0.attn_k.weight" ps == Just [4,8] &&
            ws == ok (initialize cfg 42) && ws /= ok (initialize cfg 43))
        (error "Transformer schema or initialization")
    parity ws
    grads <- valueAndGrad ps inputs loss ws batch
    let (baseline,ds) = ok grads
        valid (_,gs) = all (\g -> not (isNaN g || isInfinite g)) gs && any (/=0) gs
    unless (map fst ds == map fst ps && all valid ds) (error "missing Transformer gradients")
    let program = ok (compile (AdamW 0.005 0.9 0.999 1e-8 0.01) ps inputs loss)
    train program baseline
    putStrLn "Tiny Transformer PASS"

-- Compare the entire serialized bank, including AdamW state and step number.
train program baseline = bracket create removeFile $ \path -> bracket create removeFile $ \final -> do
    let tag = "tiny-v1:" ++ show cfg
        save file s n = do
            count <- saveCheckpoint s file tag
            unless (ok count == n) (error "Transformer checkpoint step")
        advance n s = fmap (map ok) (replicateM n (step s batch))
    direct <- withSession program ws $ \s -> do
        first <- advance 3 s
        save path s 3
        rest <- advance 5 s
        unless (head first == baseline && last rest < baseline) (error (show (first,rest)))
        putStrLn ("Tiny Transformer AdamW loss=" ++ show (baseline,last rest))
        save final s 8
        parameters s
    parity (ok direct)
    resumed <- withSession program (ok (initialize cfg 99)) $ \s -> do
        count <- restoreCheckpoint s path tag
        unless (ok count == 3) (error "Transformer restore step")
        losses <- advance 5 s
        last losses `seq` save path s 8
    ok resumed `seq` return ()
    actual <- bytes path
    expected <- bytes final
    unless (actual == expected) (error "Transformer checkpoint mismatch")
    putStrLn "Tiny Transformer 3 -> 8 checkpoint BITWISE PASS"
  where
    create = do
        (path,h) <- openBinaryTempFile "build" "tiny.tmp"
        hClose h
        return path
    bytes path = bracket (openBinaryFile path ReadMode) hClose $ \h -> do
        n <- fmap fromInteger (hFileSize h)
        bracket (mallocArray n) free $ \p -> do
            count <- hGetBuf h p n
            unless (count == n && n > 0) (error "Transformer checkpoint read")
            peekArray n p :: IO [Word8]
