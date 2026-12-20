module Model.FFNPlan (FFNPlan, prepareFFN, runFFN) where

import Model.FFNExpression
import Model.Projection
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

type Trace b = String -> Integer -> b -> IO ()
type Step b = Integer -> Trace b -> IO ()
newtype FFNPlan b = FFNPlan (Step b)

-- Build once: a value carries its workspace and the ordered operations
-- needed to produce it. No graph construction occurs during token execution.
data Bound b = Bound b (Step b)

prepareFFN :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (FFNPlan b)
prepareFFN s layer weights ops (TransformerBuffers x z w _ _ _ _ y g u _) = do
    if d <= 0 || f <= 0 then Left "ffn: invalid dimensions" else return ()
    if epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "ffn: invalid epsilon" else return ()
    result <- expressFFN algebra (ffnNorm weights) (ffnGate weights)
        (ffnUp weights) (ffnDown weights) (Bound x (\_ _ -> return ()))
    case result of Bound _ execute -> return (FFNPlan execute)
  where
    d = embeddingDim s
    f = feedForwardDim s
    algebra = FFNOps norm pair activate down residual
    norm weight (Bound input prev) = return (Bound z (\pos trace -> do
        prev pos trace
        opReadWeight ops weight w
        opCopy ops d input z
        opRms ops d (epsilon s) w z
        trace "input" d z))
    pair gate up (Bound input prev) = do
        group <- projectionGroup d input [Projection "ffn_gate" f gate g, Projection "ffn_up" f up u]
        -- Both outputs are produced by one group. The second carries no
        -- execution prefix; activate consumes the pair in expression order.
        return (Bound g (\pos trace -> do
            prev pos trace
            runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
            trace "gate" f g
            trace "up" f u), Bound u (\_ _ -> return ()))
    activate (Bound gate prev) (Bound up other) = return (Bound gate (\pos trace -> do
        prev pos trace
        other pos trace
        opGate ops f gate up
        trace "hidden" f gate))
    down weight (Bound input prev) = do
        group <- projectionGroup f input [Projection "ffn_down" d weight y]
        return (Bound y (\pos trace -> do
            prev pos trace
            runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
            trace "down" d y))
    residual (Bound input prev) (Bound output next) = return (Bound input (\pos trace -> do
        prev pos trace
        next pos trace
        opAdd ops d output input))

runFFN :: FFNPlan b -> Integer -> Trace b -> IO ()
runFFN (FFNPlan execute) = execute
