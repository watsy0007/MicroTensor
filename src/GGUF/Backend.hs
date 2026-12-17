{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Backend (ComputeMode(..), Backend, selectBackend, scalarIntBackend, backendMode, backendName, backendCode) where
import Foreign.C.Types (CInt)
foreign import ccall "mt_runtime_float_backend" floatBackend :: IO CInt
foreign import ccall "mt_runtime_int_backend" intBackend :: IO CInt
data ComputeMode = FloatActivation | Int8Activation | DualInt8Activation | OutlierInt8Activation deriving (Eq, Show)
data Backend = Backend ComputeMode CInt
backendMode :: Backend -> ComputeMode
backendMode (Backend m _) = m
backendCode :: Backend -> CInt
backendCode (Backend _ c) = c
backendName :: Backend -> String
backendName (Backend FloatActivation 1) = "halfvec"
backendName (Backend FloatActivation _) = "generic-float"
backendName (Backend Int8Activation 5) = "vec2-hw"
backendName (Backend Int8Activation _) = "integer-scalar"
backendName (Backend DualInt8Activation 5) = "dual-d4"
backendName (Backend DualInt8Activation _) = "dual-scalar"
backendName (Backend OutlierInt8Activation 5) = "outlier-o0"
backendName (Backend OutlierInt8Activation _) = "outlier-scalar"
selectBackend :: ComputeMode -> IO Backend
selectBackend m = do
    c <- case m of
        FloatActivation -> floatBackend
        Int8Activation -> intBackend
        DualInt8Activation -> intBackend
        OutlierInt8Activation -> intBackend
    return (Backend m c)

scalarIntBackend :: Backend
scalarIntBackend = Backend Int8Activation 0
