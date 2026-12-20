{-# LANGUAGE ForeignFunctionInterface #-}
module ValidateMetalRuntime where
import Backend.TransformerMetal
import GGUF.Architecture
import qualified Runtime.Acceptance as A
import qualified Runtime.Benchmark as Bench
import Foreign.Ptr
import Foreign.C.Types
import Foreign.Storable (poke)
import Control.Monad (unless)
import System.Environment (getArgs)

import Backend.GeneratedMetal (select)

main = do
    args <- getArgs
    case args of
        mode:rest | mode `elem` ["native","generated"] -> do
            let open = if mode == "generated" then withMetalSessionKernels select else withMetalSession
            case rest of
                [path,vocab] -> A.runArgs [path,vocab] open
                [path,ctx,count,trials] -> Bench.run path (\m cap -> open m cap (\_ _ -> return ())) (read ctx) (read count) (read trials)
                _ -> error "expected MODEL VOCAB or MODEL CONTEXT COUNT TRIALS"
        _ -> error "expected native/generated ..."
