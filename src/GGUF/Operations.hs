{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Operations
    ( FloatBuffer, withFloatRows, withFloatBuffer, withBufferPtr, bufferCapacity
    , readRowsInto, readRowInto, embeddingLookup
    ) where
import GGUF.Storage
import Runtime.Storage (validFloatCapacity)
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, plusPtr, nullPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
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
    unless (validFloatCapacity n) (bad "invalid capacity")
    bracket (mallocBytes (fromInteger (n*4))) free $ \p -> do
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

-- Dense matrix and borrowed row views share the same scoped lifetime.
withFloatRows :: Integer -> Integer -> (FloatBuffer -> [FloatBuffer] -> IO a) -> IO a
withFloatRows rows width action
    | rows <= 0 || width <= 0 = bad "invalid row shape"
    | otherwise = withFloatBuffer (rows*width) $ \matrix@(FloatBuffer _ p live) ->
        action matrix [FloatBuffer width (p `plusPtr` fromInteger (4*i*width)) live | i <- [0..rows-1]]
