{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Activation (ActivationWorkspace, withActivationWorkspace, quantizeInto, quantizedMatVecInto, floatMatVecInto) where
import GGUF.Backend
import GGUF.Storage
import GGUF.Operations
import GGUF.MatVec (matVecInto)
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef
import Data.Int (Int64, Int8)
import Data.Word (Word8)
import Foreign.Ptr (Ptr, nullPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.C.Types (CInt)
foreign import ccall "mt_activation_quantize" quant :: Ptr Float -> Int64 -> Ptr Int8 -> Ptr Float -> IO CInt
foreign import ccall "mt_runtime_int_matvec" imv :: CInt -> Ptr Word8 -> Int64 -> Ptr Int8 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_runtime_float_matvec" fmv :: CInt -> Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
-- Fixed capacity, current valid width (zero means uninitialized), live flag.
data ActivationWorkspace = Workspace Integer (Ptr Int8) (Ptr Float) (IORef Integer) (IORef Bool)
bad :: String -> IO a
bad s = ioError (userError ("GGUF activation: " ++ s))
limit :: Integer
limit = toInteger (maxBound :: Int64)
withActivationWorkspace :: Integer -> (ActivationWorkspace -> IO a) -> IO a
withActivationWorkspace n action = do
    unless (n > 0 && n `mod` 32 == 0 && n*4 <= toInteger (maxBound :: Int) && n <= limit) (bad "invalid capacity")
    bracket (mallocBytes (fromInteger n)) free $ \q ->
        bracket (mallocBytes (fromInteger (n `div` 8))) free $ \d -> do
            unless (q /= nullPtr && d /= nullPtr) (bad "allocation failed")
            valid <- newIORef 0
            bracket (newIORef True) (\r -> writeIORef r False) $ \live ->
                action (Workspace n q d valid live)
-- Single-threaded. Invalidate before any attempt, including failed quantization.
quantizeInto :: Integer -> FloatBuffer -> ActivationWorkspace -> IO ()
quantizeInto n x (Workspace cap q d valid live) = do
    active <- readIORef live
    unless active (bad "workspace closed")
    writeIORef valid 0
    unless (n > 0 && n `mod` 32 == 0 && n <= cap && n <= bufferCapacity x) (bad "invalid width")
    withBufferPtr x $ \p -> do
        rc <- quant p (fromInteger n) q d
        unless (rc == 0) (bad "quantization failed")
        writeIORef valid n
quantizedMatVecInto :: Backend -> StorageView -> ActivationWorkspace -> FloatBuffer -> IO ()
quantizedMatVecInto backend v (Workspace _ q d valid live) y = do
    active <- readIORef live
    unless active (bad "workspace closed")
    n <- readIORef valid
    let l = viewLayout v; rows = rowCount l; bytes = storageBytes l
    unless (backendMode backend == Int8Activation && storageType l == Q8_0 && n > 0 && n == rowWidth l && rows <= bufferCapacity y && all (<=limit) [n,rows,bytes]) (bad "invalid integer matvec")
    withBufferPtr y $ \out -> withStorageBytes v $ \_ w -> do
        rc <- imv (backendCode backend) w (fromInteger bytes) q d (fromInteger n) out (fromInteger rows)
        unless (rc == 0) (bad "integer matvec failed")
floatMatVecInto :: Backend -> StorageView -> FloatBuffer -> FloatBuffer -> IO ()
floatMatVecInto backend v x y = do
    unless (backendMode backend == FloatActivation) (bad "expected float backend")
    let l = viewLayout v; n = rowWidth l; rows = rowCount l; bytes = storageBytes l
    case storageType l of
        F32 -> matVecInto v x y
        Q8_0 -> do
            unless (n <= bufferCapacity x && rows <= bufferCapacity y && all (<=limit) [n,rows,bytes]) (bad "invalid float matvec")
            withBufferPtr x $ \p -> withBufferPtr y $ \out -> do
                unless (p /= out) (bad "input/output alias")
                withStorageBytes v $ \_ w -> do
                    rc <- fmv (backendCode backend) w (fromInteger bytes) p (fromInteger n) out (fromInteger rows)
                    unless (rc == 0) (bad "float matvec failed")
        _ -> bad "unsupported storage"
