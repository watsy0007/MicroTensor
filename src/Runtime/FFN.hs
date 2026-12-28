-- | Shared CPU/Metal preparation. Workspace is reused serially across layers.
module Runtime.FFN (withBatch) where

import qualified Compiler.FFN as C
import Model.TransformerTypes
import GGUF.Architecture (ModelSpec(..))
import Control.Monad (unless)

withBatch :: ModelSpec -> Integer -> TransformerOps w b -> b -> b
    -> (Integer -> (b -> IO r) -> IO r)
    -> (String -> Integer -> Integer -> w -> IO (Integer -> b -> b -> IO ()))
    -> ((LayerWeights w -> IO (Integer -> IO ())) -> IO r) -> IO r
withBatch spec rows ops hidden normScratch allocate prepare use = do
    template <- either (ioError . userError) return (C.compile rows d f (epsilon spec))
    let acquire [] env = use (bind template env)
        acquire ((i,n):rest) env = allocate n (\b -> acquire rest ((i,b):env))
    acquire (C.slots template) []
  where
    d = embeddingDim spec
    f = feedForwardDim spec
    bind template env layer = do
        let buffer i = maybe (ioError (userError "FFN: missing buffer")) return (lookup i env)
            command (C.Normalize dst) = do
                z <- buffer dst
                return (\m -> do
                    opReadWeight ops (ffnNorm layer) normScratch
                    opCopy ops (m*d) hidden z
                    opHeadNorm ops d m (epsilon spec) normScratch z)
            command (C.Project role src dst) = do
                let (name,k,n,weight) = case role of
                        C.Gate -> ("ffn_gate",d,f,ffnGate layer)
                        C.Up -> ("ffn_up",d,f,ffnUp layer)
                        C.Down -> ("ffn_down",f,d,ffnDown layer)
                run <- prepare name k n weight
                x <- buffer src
                y <- buffer dst
                return (\m -> run m x y)
            command (C.Activate lhs rhs) = do
                g <- buffer lhs
                u <- buffer rhs
                return (\m -> opGate ops (m*f) g u)
            command (C.Residual src) = do
                o <- buffer src
                return (\m -> opAdd ops (m*d) o hidden)
        commands <- mapM command (C.steps template)
        return (\m -> do
            unless (m > 0 && m <= C.capacity template) (ioError (userError "FFN: invalid row count"))
            mapM_ (\run -> run m) commands)
