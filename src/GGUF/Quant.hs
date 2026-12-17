{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Quant (withDequantizedQ8Row) where
import GGUF.Mapped
import GGUF.Layout
import GGUF.Tensor
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, plusPtr, nullPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.C.Types (CInt)

foreign import ccall "mt_q8_dequant" dequant :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> IO CInt

-- Temporary FP32 row, valid only during the callback; never retain its pointer.
withDequantizedQ8Row :: MappedModel -> String -> Integer -> (Int -> Ptr Float -> IO a) -> IO a
withDequantizedQ8Row model name row action = withTensorView model name $ \r p -> do
    let t = rangeTensor r
    case tensorShape t of
        d:ds -> do
            let width = toInteger d
                rows = product (map toInteger ds)
                stride = (width `div` 32) * 34
            unless (tensorType t == Q8_0 && width > 0 && width `mod` 32 == 0 && row >= 0 && row < rows && width * 4 <= toInteger (maxBound :: Int) && stride * rows == rangeBytes r) bad
            bracket (mallocBytes (fromInteger (width * 4))) free $ \dst -> do
                unless (dst /= nullPtr) bad
                rc <- dequant (p `plusPtr` fromInteger (row * stride)) (fromInteger stride) dst (fromInteger width)
                unless (rc == 0) bad
                action (fromInteger width) dst
        _ -> bad
  where bad = ioError (userError "GGUF Q8_0: invalid row or storage")
