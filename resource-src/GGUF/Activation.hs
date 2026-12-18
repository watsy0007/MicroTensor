{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Activation (ActivationWorkspace, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto, floatMatVecInto) where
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
import Foreign.Ptr (Ptr, nullPtr, castPtr)
import Foreign.C.Types (CInt)
foreign import ccall "mt_activation_quantize" quant :: Ptr Float -> Int64 -> Ptr Int8 -> Ptr Float -> IO CInt
foreign import ccall "mt_runtime_int_matvec" imv :: CInt -> Ptr Word8 -> Int64 -> Ptr Int8 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_runtime_float_matvec" fmv :: CInt -> Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_dual_quantize" dualQuant :: Ptr Float -> Int64 -> Ptr Int8 -> Ptr Float -> Ptr Int8 -> Ptr Float -> IO CInt
foreign import ccall "mt_outlier_quantize" outlierQuant :: Ptr Float -> Int64 -> Ptr Int8 -> Ptr Float -> Ptr Word8 -> Ptr Float -> IO CInt
foreign import ccall "mt_dual_matvec" dualScalar :: ExtendedMatVec
foreign import ccall "mt_dual_opt4" dualD4 :: ExtendedMatVec
foreign import ccall "mt_outlier_matvec" outlierScalar :: OutlierMatVec
foreign import ccall "mt_outlier_sdot" outlierO0 :: OutlierMatVec
type ExtendedMatVec = Ptr Word8 -> Int64 -> Ptr Int8 -> Ptr Float -> Ptr Int8 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
type OutlierMatVec = Ptr Word8 -> Int64 -> Ptr Int8 -> Ptr Float -> Ptr Word8 -> Ptr Float -> Int64 -> Ptr Float -> Int64 -> IO CInt
-- Fixed capacity, current valid width (zero means uninitialized), live flag.
data ActivationWorkspace = Workspace ComputeMode Integer (Ptr Int8) (Ptr Float) (Ptr Int8) (Ptr Float) (IORef Integer) (IORef Bool)
bad :: String -> IO a
bad s = ioError (userError ("GGUF activation: " ++ s))
limit :: Integer
limit = toInteger (maxBound :: Int64)
withActivationWorkspace :: Integer -> (ActivationWorkspace -> IO a) -> IO a
withActivationWorkspace = withActivationWorkspaceMode Int8Activation
withActivationWorkspaceMode :: ComputeMode -> Integer -> (ActivationWorkspace -> IO a) -> IO a
withActivationWorkspaceMode mode n action = do
    unless (mode /= FloatActivation) (bad "float workspace not required")
    unless (n > 0 && n `mod` 32 == 0 && n*4 <= toInteger (maxBound :: Int) && n <= limit) (bad "invalid capacity")
    bracket (trackedMalloc (fromInteger n)) trackedFree $ \q ->
        bracket (trackedMalloc (fromInteger (n `div` 8))) trackedFree $ \d -> do
            unless (q /= nullPtr && d /= nullPtr) (bad "allocation failed")
            let extra = case mode of
                    DualInt8Activation -> n
                    OutlierInt8Activation -> n `div` 32
                    _ -> 0
                allocate size = if size == 0 then return nullPtr else trackedMalloc (fromInteger size)
                release p = unless (p == nullPtr) (trackedFree p)
            bracket (allocate extra) release $ \q2 ->
                bracket (allocate (if extra == 0 then 0 else n `div` 8)) release $ \d2 -> do
                    unless (extra == 0 || (q2 /= nullPtr && d2 /= nullPtr)) (bad "allocation failed")
                    valid <- newIORef 0
                    bracket (newIORef True) (\r -> writeIORef r False) $ \live ->
                        action (Workspace mode n q d q2 d2 valid live)
-- Single-threaded. Invalidate before any attempt, including failed quantization.
quantizeInto :: Integer -> FloatBuffer -> ActivationWorkspace -> IO ()
quantizeInto n x (Workspace mode cap q d q2 d2 valid live) = do
    active <- readIORef live
    unless active (bad "workspace closed")
    writeIORef valid 0
    unless (n > 0 && n `mod` 32 == 0 && n <= cap && n <= bufferCapacity x) (bad "invalid width")
    withBufferPtr x $ \p -> do
        rc <- case mode of
            Int8Activation -> quant p (fromInteger n) q d
            DualInt8Activation -> dualQuant p (fromInteger n) q d q2 d2
            OutlierInt8Activation -> outlierQuant p (fromInteger n) q d (castPtr q2) d2
            _ -> bad "invalid workspace mode"
        unless (rc == 0) (bad "quantization failed")
        writeIORef valid n
quantizedMatVecInto :: Backend -> StorageView -> ActivationWorkspace -> FloatBuffer -> IO ()
quantizedMatVecInto backend v (Workspace mode _ q d q2 d2 valid live) y = do
    active <- readIORef live
    unless active (bad "workspace closed")
    n <- readIORef valid
    let l = viewLayout v; rows = rowCount l; bytes = storageBytes l
    unless (backendMode backend == mode && mode /= FloatActivation && storageType l == Q8_0 && n > 0 && n == rowWidth l && rows <= bufferCapacity y && all (<=limit) [n,rows,bytes]) (bad "invalid integer matvec")
    withBufferPtr y $ \out -> withStorageBytes v $ \_ w -> do
        let extended kernel extra = kernel w (fromInteger bytes) q d extra d2 (fromInteger n) out (fromInteger rows)
            dispatch scalar hw extra = case backendCode backend of
                0 -> extended scalar extra
                5 -> extended hw extra
                _ -> bad "invalid backend code"
        rc <- case mode of
            Int8Activation -> imv (backendCode backend) w (fromInteger bytes) q d (fromInteger n) out (fromInteger rows)
            DualInt8Activation -> dispatch dualScalar dualD4 q2
            OutlierInt8Activation -> dispatch outlierScalar outlierO0 (castPtr q2)
            _ -> bad "invalid workspace mode"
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


-- M454 test-only resource instrumentation.
foreign import ccall "mt454_alloc"
    resourceAlloc :: Int -> CInt -> IO (Ptr a)

foreign import ccall "mt454_free"
    resourceFree :: Ptr a -> CInt -> IO ()

trackedMalloc :: Int -> IO (Ptr a)
trackedMalloc n = resourceAlloc n 1

trackedFree :: Ptr a -> IO ()
trackedFree p = resourceFree p 1
