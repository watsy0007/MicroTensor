module Model.FFNPlan (FFNPlan, prepareFFN, runFFN) where

import Model.FFNExpression
import Model.Projection
import Runtime.ModelPlan
import Runtime.Memory (LiveRange(..), liveRanges)
import Control.Monad (unless)
import Tensor (NodeId)
import Model.TransformerTypes (TransformerOps(..), LayerWeights(..), TransformerBuffers(..))
import GGUF.Architecture (ModelSpec(..))

type Trace b = String -> Integer -> b -> IO ()
type Step b = Integer -> Trace b -> IO ()
newtype FFNPlan b = FFNPlan (Step b)

-- Each value identifies its logical producer, not its physical buffer.
data Bound = Bound Role NodeId

-- Logical storage roles are resolved only after DAG validation.
data Role = X | Z | G | U | Y deriving (Eq,Show)

-- Only the two existing in-place operations may overlap at a boundary.
checkBindings :: [(NodeId,Role)] -> [(NodeId,NodeId)] -> [LiveRange] -> Either String ()
checkBindings bindings aliases ranges = do
    placed <- mapM resolve ranges
    unless (and [safe a b | a <- placed, b <- placed, ident a < ident b])
        (Left "ffn: overlapping workspace roles")
  where
    resolve r@(LiveRange i _ _) = case lookup i bindings of
        Nothing -> Left "ffn: missing workspace role"
        Just role -> Right (r,role)
    ident (LiveRange i _ _,_) = i
    safe (LiveRange i a b,r) (LiveRange j c e,t) =
        r /= t || b < c || e < a ||
        (b == c && (i,j) `elem` aliases)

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
    let Build build = expressFFN algebra (ffnNorm weights) (d, Projection "ffn_gate" f (ffnGate weights) G, "gate")
            (d, Projection "ffn_up" f (ffnUp weights) U, "up")
            (f, Projection "ffn_down" d (ffnDown weights) Y, "down") (Bound X 0)
    (Bound _ output,_,tasks) <- build 1 []
    live <- liveTasks [0] [output] (reverse tasks)
    let ranges = liveRanges [0] [output] [(i,ds) | Task i ds _ <- live]
        bindings = (0,X):[(i,role) | Task i _ (role,_,_) <- live]
        aliases = [(source,i) | Task i _ (_,Just source,_) <- live]
    checkBindings bindings aliases ranges
    scheduled <- scheduleProjections [bind action | Task _ _ (_,_,action) <- live]
    let steps = map lower scheduled
    return (FFNPlan (\pos trace -> mapM_ (\step -> step pos trace) steps))
  where
    d = embeddingDim s
    f = feedForwardDim s
    algebra = FFNOps norm project activate residual
    physical X = x
    physical Z = z
    physical G = g
    physical U = u
    physical Y = y
    bind (Compute action) = Compute action
    bind (Project i width input (Projection name n weight buffer) action) =
        Project i width (physical input) (Projection name n weight (physical buffer)) action
    lower (Left action) = action
    lower (Right (group,traces)) = \pos trace -> do
        runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
        mapM_ (\action -> action pos trace) traces
    norm weight (Bound input prev) = do
        i <- emit [prev] (Z,Nothing,Compute (\_ trace -> do
            opReadWeight ops weight w
            opCopy ops d (physical input) z
            opRms ops d (epsilon s) w z
            trace "input" d z))
        return (Bound Z i)
    project (width,p@(Projection _ n _ buffer),name) (Bound input prev) = do
        i <- emit [prev] (buffer,Nothing,Project prev width input p (\_ trace -> trace name n (physical buffer)))
        return (Bound buffer i)
    activate (Bound gate prev) (Bound up other) = do
        i <- emit [prev,other] (gate,Just prev,Compute (\_ trace -> do
            opGate ops f (physical gate) (physical up)
            trace "hidden" f (physical gate)))
        return (Bound gate i)
    residual (Bound input prev) (Bound output next) = do
        i <- emit [prev,next] (input,Just prev,Compute (\_ _ -> opAdd ops d (physical output) (physical input)))
        return (Bound input i)

runFFN :: FFNPlan b -> Integer -> Trace b -> IO ()
runFFN (FFNPlan execute) = execute
