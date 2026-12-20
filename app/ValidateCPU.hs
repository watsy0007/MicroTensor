{-# LANGUAGE ForeignFunctionInterface #-}
module ValidateCPU where
import qualified Backend.TransformerCPU as CPU
import qualified Backend.CPU as N
import GGUF.Architecture
import GGUF.Backend
import GGUF.Operations
import qualified Runtime.Acceptance as A
import qualified Runtime.Benchmark as B
import Foreign.Ptr
import Foreign.C.Types
import Control.Monad (unless, when)
import Data.List (isSuffixOf)
import System.Environment (getArgs, lookupEnv)

import Backend.GeneratedCPU (select)

main = do
    args <- getArgs
    case args of
        mode:precision:rest | mode `elem` ["native","generated"] && precision `elem` ["float","dual"] -> do
            let cm = if precision == "dual" then DualInt8Activation else FloatActivation
                open = if mode == "generated" then CPU.withSessionKernels select else CPU.withSession
                session m cap emit = open (\_ -> return ()) cm CPU.StrictPrecision False m cap emit
            case rest of
                [path,vocab] -> A.runArgs [path,vocab] $ \m cap emit -> session m cap $ \name n b -> when ("_logits" `isSuffixOf` name) (withBufferPtr b (emit n))
                [path,ctx,count,trials] -> B.run path (\m cap -> session m cap (\_ _ _ -> return ())) (read ctx) (read count) (read trials)
                _ -> error "expected MODEL VOCAB or MODEL CONTEXT COUNT TRIALS"
        _ -> error "expected native/generated float/dual ..."
