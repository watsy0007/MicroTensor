{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Quant (withDequantizedQ8Row, withDequantizedQ8ViewRow) where
import GGUF.Mapped (MappedModel)
import GGUF.Storage
import GGUF.Tensor (GGMLType(Q8_0))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.C.Types (CInt)

foreign import ccall "mt_q8_dequant" dequant :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> IO CInt

withDequantizedQ8Row :: MappedModel -> String -> Integer -> (Int -> Ptr Float -> IO a) -> IO a
withDequantizedQ8Row m name row action = do
    v <- openStorageView m name
    withDequantizedQ8ViewRow v row action

-- Temporary FP32 row, valid only during the callback.
withDequantizedQ8ViewRow :: StorageView -> Integer -> (Int -> Ptr Float -> IO a) -> IO a
withDequantizedQ8ViewRow v row action = do
    let l = viewLayout v
        width = rowWidth l
    unless (storageType l == Q8_0 && width * 4 <= toInteger (maxBound :: Int)) bad
    withRowBytes v row $ \bytes src ->
        bracket (mallocBytes (fromInteger (width * 4))) free $ \dst -> do
            unless (dst /= nullPtr) bad
            rc <- dequant src (fromInteger bytes) dst (fromInteger width)
            unless (rc == 0) bad
            action (fromInteger width) dst
  where bad = ioError (userError "GGUF Q8_0: invalid row or storage")
