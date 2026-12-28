module Model.FFNPlan (FFNPlan, prepareFFN, runFFN, buildFFN) where

import qualified Compiler.FFN as C
import Model.Projection
import Runtime.PlanBuilder
import Model.LayerGraph
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

newtype FFNPlan b = FFNPlan (Step b)

prepareFFN :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (FFNPlan b)
prepareFFN s = let make = buildFFN s in \layer weights ops buffers -> do
    let Build build = make weights ops buffers (Bound X 0)
    (Bound _ output,_,tasks) <- build 1 []
    fmap FFNPlan (compileGraph ops buffers layer output (reverse tasks))

buildFFN :: ModelSpec -> LayerWeights w -> TransformerOps w b -> TransformerBuffers b
    -> Bound -> Build (Payload w b) Bound
buildFFN s = bind (C.compile 1 (embeddingDim s) (feedForwardDim s) (epsilon s))
  where
    bind (Left err) _ _ _ _ = Build (\_ _ -> Left err)
    bind (Right template) weights ops buffers input =
        lowerSteps s weights ops buffers input (C.steps template)

-- Keep the decoder's physical roles, projection groups and trace hooks.
-- Slots name the latest logical producer, including in-place updates.
lowerSteps :: ModelSpec -> LayerWeights w -> TransformerOps w b -> TransformerBuffers b
    -> Bound -> [C.Step] -> Build (Payload w b) Bound
lowerSteps s weights ops buffers@(TransformerBuffers _ z w _ _ _ _ _ _ _ _) input = go []
  where
    d = embeddingDim s
    f = feedForwardDim s
    descriptor C.Gate = (d, Projection "ffn_gate" f (ffnGate weights) G, "gate")
    descriptor C.Up = (d, Projection "ffn_up" f (ffnUp weights) U, "up")
    descriptor C.Down = (f, Projection "ffn_down" d (ffnDown weights) Y, "down")
    readSlot env i = case lookup i env of
        Just v -> return v
        Nothing -> Build (\_ _ -> Left "FFN: missing producer")
    go env (C.Normalize dst:rest) = do
        value <- norm (ffnNorm weights) input
        go ((dst,value):env) rest
    go env (C.Project role src dst:rest) = do
        source <- readSlot env src
        value <- project (descriptor role) source
        go ((dst,value):env) rest
    go env (C.Activate a b:rest) = do
        g <- readSlot env a
        u <- readSlot env b
        value <- activate g u
        go ((a,value):env) rest
    go env [C.Residual src] = readSlot env src >>= residual input
    go _ _ = Build (\_ _ -> Left "FFN: invalid step sequence")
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
