{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Tokenizer (Tokenizer, withTokenizer, encode, encodeUTF8, emitToken, finishText) where
import GGUF.Mapped
import GGUF.Model
import GGUF.Metadata
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8)
import Data.Char (ord)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.C.Types (CInt)
import Foreign.Marshal.Array (withArray)

foreign import ccall "mt_bpe_open" open :: Ptr Word8 -> Int64 -> Int64 -> Ptr Word8 -> Int64 -> Int64 -> Ptr Word8 -> Int64 -> CInt -> CInt -> IO (Ptr ())
foreign import ccall "mt_bpe_close" close :: Ptr () -> IO ()
foreign import ccall "mt_bpe_encode" encodeNative :: Ptr () -> Ptr Word8 -> Int64 -> IO Int64
foreign import ccall "mt_bpe_id" tokenId :: Ptr () -> Int64 -> IO Int64
foreign import ccall "mt_bpe_emit" emitNative :: Ptr () -> Int64 -> IO CInt
foreign import ccall "mt_bpe_finish" finishNative :: Ptr () -> IO CInt
newtype Tokenizer = Tokenizer (Ptr ())
bad :: String -> IO a
bad = ioError . userError
withTokenizer :: MappedModel -> (Tokenizer -> IO a) -> IO a
withTokenizer m action = do
    let meta k = case lookupMetadata ("tokenizer.ggml." ++ k) (mappedDescriptor m) of
            Just (MetadataEntry _ _ v) -> Just v
            _ -> Nothing
    unless (meta "model" == Just (VString "gpt2")) (bad "unsupported tokenizer model")
    pre <- case meta "pre" of
        Just (VString "qwen2") -> return 0
        Just (VString "smollm") -> return 1
        _ -> bad "unsupported pre-tokenizer"
    unless (all (\k -> meta k /= Just (VBool True)) ["add_bos_token", "add_eos_token", "add_space_prefix"]) (bad "unsupported automatic token policy")
    let nfc = if meta "normalizer.nfc" == Just (VBool True) then 1 else 0
    withMetadataArray m "tokenizer.ggml.tokens" Str $ \vn vb vp ->
      withMetadataArray m "tokenizer.ggml.merges" Str $ \mn mb mp ->
        withMetadataArray m "tokenizer.ggml.token_type" I32 $ \tn tb tp -> do
          unless (tn == vn) (bad "token type count mismatch")
          bracket (open vp (fromInteger vb) (fromInteger vn) mp (fromInteger mb) (fromInteger mn) tp (fromInteger tb) pre nfc) close $ \p -> do
            unless (p /= nullPtr) (bad "BPE initialization failed")
            action (Tokenizer p)

utf8Bytes :: String -> [Word8]
utf8Bytes = concatMap (map fromIntegral . bytes . ord)
  where
    tailByte n = 128 + n `mod` 64
    bytes n | n < 128 = [n]
            | n < 2048 = [192+n `div` 64, tailByte n]
            | n < 65536 = [224+n `div` 4096, tailByte (n `div` 64), tailByte n]
            | otherwise = [240+n `div` 262144, tailByte (n `div` 4096), tailByte (n `div` 64), tailByte n]
encode :: Tokenizer -> String -> IO [Integer]
encode tokenizer = encodeUTF8 tokenizer . utf8Bytes

encodeUTF8 :: Tokenizer -> [Word8] -> IO [Integer]
encodeUTF8 (Tokenizer p) bs = do
    n <- withArray bs $ \b -> encodeNative p b (fromIntegral (length bs))
    unless (n >= 0) (bad "BPE encoding failed")
    mapM (\i -> do t <- tokenId p i; unless (t >= 0) (bad "invalid BPE token"); return (toInteger t)) [0..n-1]
emitToken :: Tokenizer -> Integer -> IO ()
emitToken (Tokenizer p) t = do
    r <- emitNative p (fromInteger t)
    unless (r == 0) (bad "BPE output failed")
finishText :: Tokenizer -> IO ()
finishText (Tokenizer p) = do
    r <- finishNative p
    unless (r == 0) (bad "BPE flush failed")
