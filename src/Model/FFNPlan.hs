module Model.FFNPlan (FFNPlan, prepareFFN, runFFN, buildFFN) where

import Model.FFNExpression
import Model.Projection
import Runtime.PlanBuilder
import Model.LayerGraph
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

newtype FFNPlan b = FFNPlan (Step b)

prepareFFN :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (FFNPlan b)
prepareFFN s layer weights ops buffers = do
    let Build build = buildFFN s weights ops buffers (Bound X 0)
    (Bound _ output,_,tasks) <- build 1 []
    fmap FFNPlan (compileGraph ops buffers layer output (reverse tasks))

buildFFN :: ModelSpec -> LayerWeights w -> TransformerOps w b -> TransformerBuffers b
    -> Bound -> Build (Payload w b) Bound
buildFFN s weights ops buffers@(TransformerBuffers _ z w _ _ _ _ _ _ _ _) input = do
    Build (\i ts -> if d <= 0 || f <= 0 || epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "ffn: invalid configuration" else Right ((),i,ts))
    expressFFN algebra (ffnNorm weights) (d, Projection "ffn_gate" f (ffnGate weights) G, "gate")
        (d, Projection "ffn_up" f (ffnUp weights) U, "up")
        (f, Projection "ffn_down" d (ffnDown weights) Y, "down") input
  where
    d = embeddingDim s
    f = feedForwardDim s
    algebra = FFNOps norm project activate residual
    buf = physical buffers
    norm weight (Bound input prev) = do
        i <- emit [prev] (Z,Nothing,Compute (\_ trace -> do
            opReadWeight ops weight w
            opCopy ops d (buf input) z
            opRms ops d (epsilon s) w z
            trace "input" d z))
        return (Bound Z i)
    project (width,p@(Projection _ n _ buffer),name) (Bound input prev) = do
        i <- emit [prev] (buffer,Nothing,Project prev width input p (\_ trace -> trace name n (buf buffer)))
        return (Bound buffer i)
    activate (Bound gate prev) (Bound up other) = do
        i <- emit [prev,other] (gate,Just prev,Compute (\_ trace -> do
            opGate ops f (buf gate) (buf up)
            trace "hidden" f (buf gate)))
        return (Bound gate i)
    residual (Bound input prev) (Bound output next) = do
        i <- emit [prev,next] (input,Just prev,Compute (\_ _ -> opAdd ops d (buf output) (buf input)))
        return (Bound input i)

runFFN :: FFNPlan b -> Integer -> Trace b -> IO ()
runFFN (FFNPlan execute) = execute
