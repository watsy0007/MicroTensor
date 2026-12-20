module Model.FFNPlan (FFNPlan, prepareFFN, runFFN) where

import Model.FFNProjection
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

-- Bound workspace and operations; position remains a runtime parameter.
newtype FFNPlan b = FFNPlan (Integer -> (String -> Integer -> b -> IO ()) -> IO ())

prepareFFN :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (FFNPlan b)
prepareFFN s layer weights ops (TransformerBuffers x z w _ _ _ _ y g u _) = do
    p <- ffnProjection d f (ffnGate weights) (ffnUp weights) (ffnDown weights) z g u y
    if epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "ffn: invalid epsilon"
        else return (FFNPlan (execute p))
  where
    d = embeddingDim s
    f = feedForwardDim s
    execute p pos trace = do
        opReadWeight ops (ffnNorm weights) w
        opCopy ops d x z
        opRms ops d (epsilon s) w z
        trace "input" d z
        runGateUp (opPrepare ops) (opProject ops layer pos) p
        trace "gate" f g
        trace "up" f u
        opGate ops f g u
        trace "hidden" f g
        runDown (opPrepare ops) (opProject ops layer pos) p
        trace "down" d y
        opAdd ops d y x

runFFN :: FFNPlan b -> Integer -> (String -> Integer -> b -> IO ()) -> IO ()
runFFN (FFNPlan execute) = execute
