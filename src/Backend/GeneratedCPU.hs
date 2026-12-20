{-# LANGUAGE ForeignFunctionInterface #-}
module Backend.GeneratedCPU (select) where
import qualified Backend.TransformerCPU as CPU
import qualified Backend.CPU as N
import GGUF.Architecture
import GGUF.Backend
import GGUF.Operations
import Foreign.Ptr
import Foreign.C.Types
import Control.Monad (unless, when)

import System.Environment (lookupEnv)

foreign import ccall "mt_kernel_find" findKernel :: CInt -> CInt -> IO CInt
foreign import ccall "mt_kernel_cpu" kernel :: CInt -> CInt -> CInt -> Double -> Ptr Float -> Ptr Float -> IO CInt

select s = do
    env <- lookupEnv "MT_GENERATED_OPS"
    let mode = maybe "all" id env
        enabled name = mode == "all" || mode == name
    unless (mode `elem` ["none","all","add","gate","rms","head"])
        (ioError (userError "invalid MT_GENERATED_OPS"))
    let d = embeddingDim s; k = headDim s
    mapM_ (\w -> do i <- findKernel 2 (fromInteger w); unless (i >= 0) (ioError (userError "missing generated norm width"))) (if architecture s == Qwen3 then [d,k] else [d])
    let run kind width rows eps x y = withBufferPtr x $ \xp -> withBufferPtr y $ \yp -> do
            rc <- kernel kind (fromInteger width) (fromInteger rows) eps xp yp
            unless (rc == 0) (ioError (userError "generated CPU kernel failed"))
        norm width rows eps w x = run 2 width rows eps x w
    return
        ( if enabled "add" then (\n a b -> run 0 n 1 0 b a) else N.add
        , if enabled "rms" then (\n -> norm n 1) else N.rms
        , if enabled "head" then norm else N.headNorm
        , if enabled "gate" then (\n g u -> run 1 n 1 0 g u) else N.gate
        )

