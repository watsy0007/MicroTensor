{-# LANGUAGE ForeignFunctionInterface #-}
-- | The caller owns the activation buffers. Borrow mapped bytes only at execution.
module Backend.ProjectionCPU (runLinear, runPrefix) where

import Compiler.Weights
import GGUF.Operations
import GGUF.Storage
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr)
import Foreign.C.Types (CInt)

foreign import ccall "mt_ffn_f32" projectF32 ::
    CInt -> Ptr Float -> Ptr Word8 -> Ptr Float -> Int64 -> Int64 -> Int64 -> IO CInt
foreign import ccall "mt_project_q8" projectQ8 ::
    Ptr Float -> Ptr Word8 -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> IO CInt

runLinear :: LinearPlan GGMLType StorageView -> FloatBuffer -> FloatBuffer -> IO ()
runLinear plan = let (m,_,_) = linearDimensions plan in runPrefix plan (toInteger m)

-- A partial prefill chunk uses only the first rows of the prepared buffers.
runPrefix :: LinearPlan GGMLType StorageView -> Integer -> FloatBuffer -> FloatBuffer -> IO ()
runPrefix plan rows x y = do
    let (m,k,n) = linearDimensions plan
        w = linearWeight plan
        v = weightResource w
        layout = viewLayout v
        bad = ioError . userError
    unless (layout == weightLayout w && rows > 0 && rows <= toInteger m
            && bufferCapacity x >= rows * toInteger k && bufferCapacity y >= rows * toInteger n)
        (bad "linear: invalid layout, row count or buffer capacity")
    withStorageBytes v $ \bytes wp -> withBufferPtr x $ \xp -> withBufferPtr y $ \yp -> do
        let dispatch f = f (fromInteger rows) (fromIntegral k) (fromIntegral n)
        rc <- case storageType layout of
            F32 -> dispatch (projectF32 (if rows == 1 then 0 else 1) xp wp yp)
            Q8_0 -> dispatch (projectQ8 xp wp yp (fromInteger bytes))
            _ -> bad "linear: unsupported weight type"
        unless (rc == 0) (bad "linear: kernel rejected projection")
