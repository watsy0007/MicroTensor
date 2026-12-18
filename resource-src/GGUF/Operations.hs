{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Operations
    ( FloatBuffer, withFloatBuffer, withBufferPtr, bufferCapacity
    , readRowsInto, readRowInto, embeddingLookup
    ) where
import GGUF.Storage
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, plusPtr, nullPtr)
import Foreign.C.Types (CInt)

foreign import ccall "mt_q8_dequant" q8 :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_f32_read" f32 :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> IO CInt

data FloatBuffer = FloatBuffer Integer (Ptr Float) (IORef Bool)
bufferCapacity :: FloatBuffer -> Integer
bufferCapacity (FloatBuffer n _ _) = n
bad :: String -> IO a
bad s = ioError (userError ("GGUF operations: " ++ s))

-- Single-threaded scoped workspace; capacity is in Float elements.
withFloatBuffer :: Integer -> (FloatBuffer -> IO a) -> IO a
withFloatBuffer n action = do
    unless (n > 0 && n*4 <= toInteger (maxBound :: Int)) (bad "invalid capacity")
    bracket (trackedMalloc (fromInteger (n*4))) trackedFree $ \p -> do
        unless (p /= nullPtr) (bad "allocation failed")
        bracket (newIORef True) (\r -> writeIORef r False) $ \r ->
            action (FloatBuffer n p r)

withBufferPtr :: FloatBuffer -> (Ptr Float -> IO a) -> IO a
withBufferPtr (FloatBuffer _ p live) action = do
    active <- readIORef live
    unless active (bad "buffer closed")
    action p

-- One mapping borrow and one native call for a contiguous row range.
-- Destination starts at element zero; unused capacity is untouched.
readRowsInto :: StorageView -> Integer -> Integer -> FloatBuffer -> IO ()
readRowsInto v first count dst = do
    let l = viewLayout v
        n = count * rowWidth l
        bytes = count * rowBytes l
    unless (first >= 0 && count > 0 && first + count <= rowCount l) (bad "invalid row range")
    unless (n <= bufferCapacity dst && n <= toInteger (maxBound :: Int64) && bytes <= toInteger (maxBound :: Int64)) (bad "insufficient capacity or range overflow")
    kernel <- case storageType l of
        F32 -> return f32
        Q8_0 -> return q8
        _ -> bad "unsupported storage type"
    withBufferPtr dst $ \out ->
        withStorageBytes v $ \_ base -> do
            rc <- kernel (base `plusPtr` fromInteger (first * rowBytes l)) (fromInteger bytes) out (fromInteger n)
            unless (rc == 0) (bad "native read failed")

readRowInto :: StorageView -> Integer -> FloatBuffer -> IO ()
readRowInto v row = readRowsInto v row 1

-- Caller selects an embedding tensor; token ID is its flattened row index.
embeddingLookup :: StorageView -> Integer -> FloatBuffer -> IO ()
embeddingLookup = readRowInto


-- M454 test-only resource instrumentation.
foreign import ccall "mt454_alloc"
    resourceAlloc :: Int -> CInt -> IO (Ptr a)

foreign import ccall "mt454_free"
    resourceFree :: Ptr a -> CInt -> IO ()

trackedMalloc :: Int -> IO (Ptr a)
trackedMalloc n = resourceAlloc n 0

trackedFree :: Ptr a -> IO ()
trackedFree p = resourceFree p 0
