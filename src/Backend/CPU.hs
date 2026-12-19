{-# LANGUAGE ForeignFunctionInterface #-}
module Backend.CPU (copy, add, rms, headNorm, rotate, attend, gate) where
import GGUF.Architecture
import GGUF.Operations
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
foreign import ccall "mt_fw_copy" fwCopy :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_add" fwAdd :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_norm" fwNorm :: Int64 -> Int64 -> Double -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_gate" fwGate :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_rope" fwRope :: Int64 -> Int64 -> Int64 -> Double -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_fw_attend" fwAttend :: Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> IO ()
gate :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
gate n g u = withBufferPtr g $ \gp -> withBufferPtr u $ \up -> fwGate (fromInteger n) gp up
copy :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
copy n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q -> fwCopy (fromInteger n) p q
add :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
add n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q -> fwAdd (fromInteger n) p q
rms :: Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
rms n = headNorm n 1
headNorm :: Integer -> Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
headNorm width count eps weights x = withBufferPtr weights $ \w -> withBufferPtr x $ \p -> fwNorm (fromInteger width) (fromInteger count) eps w p
rotate :: ModelSpec -> Integer -> Integer -> FloatBuffer -> IO ()
rotate s pos nh x = withBufferPtr x $ \p -> fwRope (fromInteger (headDim s)) (fromInteger nh) (fromInteger pos) (ropeTheta s) (if architecture s == Qwen3 then 1 else 0) p
attend :: ModelSpec -> Integer -> Integer -> Integer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> IO ()
attend s count layer pos qb kb vb kc vc scores ab =
    withBufferPtr qb $ \qp -> withBufferPtr kb $ \kp -> withBufferPtr vb $ \vp ->
    withBufferPtr kc $ \ck -> withBufferPtr vc $ \cv -> withBufferPtr scores $ \sp -> withBufferPtr ab $ \ap ->
        fwAttend (fromInteger (headDim s)) (fromInteger (heads s)) (fromInteger (kvHeads s)) (fromInteger count) (fromInteger layer) (fromInteger pos) qp kp vp ck cv sp ap
