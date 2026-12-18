{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.MatVec (matVecInto, dotRowInto) where
import GGUF.Storage
import GGUF.Operations
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, plusPtr)
import Foreign.C.Types (CInt)
foreign import ccall "mt_q8_matvec" q8 :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_f32_matvec" f32 :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
bad :: String -> IO a
bad s = ioError (userError ("GGUF matvec: " ++ s))
matVecInto :: StorageView -> FloatBuffer -> FloatBuffer -> IO ()
matVecInto v = rowsInto v 0 (rowCount (viewLayout v))
dotRowInto :: StorageView -> Integer -> FloatBuffer -> FloatBuffer -> IO ()
dotRowInto v r = rowsInto v r 1
rowsInto :: StorageView -> Integer -> Integer -> FloatBuffer -> FloatBuffer -> IO ()
rowsInto v first count x y = do
    let l = viewLayout v
        width = rowWidth l
        bytes = count * rowBytes l
        limit = toInteger (maxBound :: Int64)
    unless (first >= 0 && count > 0 && first + count <= rowCount l) (bad "invalid row range")
    unless (width <= bufferCapacity x && count <= bufferCapacity y && all (<= limit) [width,count,bytes]) (bad "capacity or range overflow")
    kernel <- case storageType l of
        F32 -> return f32
        Q8_0 -> return q8
        _ -> bad "unsupported storage type"
    withBufferPtr x $ \xp -> withBufferPtr y $ \yp -> do
        unless (xp /= yp) (bad "input/output alias")
        withStorageBytes v $ \_ p -> do
            rc <- kernel (p `plusPtr` fromInteger (first * rowBytes l)) (fromInteger bytes) xp (fromInteger width) yp (fromInteger count)
            unless (rc == 0) (bad "native matvec failed")
