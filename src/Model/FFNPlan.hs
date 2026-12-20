module Model.FFNPlan (FFNPlan, prepareFFN, runFFN) where

import Model.FFNExpression
import Model.Projection
import Runtime.ModelPlan
import Tensor (NodeId)
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

type Trace b = String -> Integer -> b -> IO ()
type Step b = Integer -> Trace b -> IO ()
newtype FFNPlan b = FFNPlan (Step b)

-- Each value identifies its logical producer, not its physical buffer.
data Bound b = Bound b NodeId

-- Small initialization-only builder. Tasks are accumulated in reverse order.
newtype Build a b = Build (NodeId -> [Task a] -> Either String (b,NodeId,[Task a]))

instance Functor (Build a) where
    fmap f m = m >>= (return . f)
instance Applicative (Build a) where
    pure x = Build (\i ts -> Right (x,i,ts))
    f <*> x = f >>= \g -> fmap g x
instance Monad (Build a) where
    Build m >>= f = Build (\i ts -> do
        (x,j,us) <- m i ts
        case f x of Build n -> n j us)

emit :: [NodeId] -> a -> Build a NodeId
emit ds action = Build (\i ts -> Right (i,i+1,Task i ds action:ts))

prepareFFN :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (FFNPlan b)
prepareFFN s layer weights ops (TransformerBuffers x z w _ _ _ _ y g u _) = do
    if d <= 0 || f <= 0 then Left "ffn: invalid dimensions" else return ()
    if epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "ffn: invalid epsilon" else return ()
    let Build build = expressFFN algebra (ffnNorm weights) (d, Projection "ffn_gate" f (ffnGate weights) g, "gate")
            (d, Projection "ffn_up" f (ffnUp weights) u, "up")
            (f, Projection "ffn_down" d (ffnDown weights) y, "down") (Bound x 0)
    (Bound _ output,_,tasks) <- build 1 []
    live <- compileTasks [0] [output] (reverse tasks)
    scheduled <- scheduleProjections live
    let steps = map lower scheduled
    return (FFNPlan (\pos trace -> mapM_ (\step -> step pos trace) steps))
  where
    d = embeddingDim s
    f = feedForwardDim s
    algebra = FFNOps norm project activate residual
    lower (Left action) = action
    lower (Right (group,traces)) = \pos trace -> do
        runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
        mapM_ (\action -> action pos trace) traces
    norm weight (Bound input prev) = do
        i <- emit [prev] (Compute (\_ trace -> do
            opReadWeight ops weight w
            opCopy ops d input z
            opRms ops d (epsilon s) w z
            trace "input" d z))
        return (Bound z i)
    project (width,p@(Projection _ n _ buffer),name) (Bound input prev) = do
        i <- emit [prev] (Project prev width input p (\_ trace -> trace name n buffer))
        return (Bound buffer i)
    activate (Bound gate prev) (Bound up other) = do
        i <- emit [prev,other] (Compute (\_ trace -> do
            opGate ops f gate up
            trace "hidden" f gate))
        return (Bound gate i)
    residual (Bound input prev) (Bound output next) = do
        i <- emit [prev,next] (Compute (\_ _ -> opAdd ops d output input))
        return (Bound input i)

runFFN :: FFNPlan b -> Integer -> Trace b -> IO ()
runFFN (FFNPlan execute) = execute
