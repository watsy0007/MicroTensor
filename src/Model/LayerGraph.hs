-- | Compose transformer layer tasks and their dependencies.
module Model.LayerGraph where
import Model.Projection
import Model.TransformerTypes
import Runtime.ModelPlan
import Runtime.Memory
import Control.Monad (unless)
import Tensor (NodeId)

type Trace b = String -> Integer -> b -> IO ()
type Step b = Integer -> Trace b -> IO ()

-- Each value identifies its logical producer, not its physical buffer.
data Bound = Bound Role NodeId

-- Logical storage roles are resolved only after DAG validation.
data Role = X | Z | G | U | Y | Q | K | V | A deriving (Eq,Show)

-- Only explicitly declared in-place operations may overlap at a boundary.
checkBindings :: [(NodeId,Role)] -> [(NodeId,NodeId)] -> [LiveRange] -> Either String ()
checkBindings bindings aliases ranges = do
    placed <- mapM resolve ranges
    unless (and [safe a b | a <- placed, b <- placed, ident a < ident b])
        (Left "layer: overlapping workspace roles")
  where
    resolve r@(LiveRange i _ _) = case lookup i bindings of
        Nothing -> Left "layer: missing workspace role"
        Just role -> Right (r,role)
    ident (LiveRange i _ _,_) = i
    safe (LiveRange i a b,r) (LiveRange j c e,t) =
        r /= t || b < c || e < a ||
        (b == c && (i,j) `elem` aliases)

type Payload w b = (Role, Maybe NodeId, ProjectionStep w Role (Step b))

physical :: TransformerBuffers b -> Role -> b
physical (TransformerBuffers x z _ v a q k y g u _) role = case role of
    X -> x
    Z -> z
    G -> g
    U -> u
    Y -> y
    Q -> q
    K -> k
    V -> v
    A -> a

compileGraph :: TransformerOps w b -> TransformerBuffers b -> Integer
    -> NodeId -> [Task (Payload w b)] -> Either String (Step b)
compileGraph ops buffers layer output tasks = do
    live <- liveTasks [0] [output] tasks
    let entries = map unpack live
        ranges = liveRanges [0] [output] [(i,ds) | (i,ds,_) <- entries]
        bindings = (0,X):[(i,r) | (i,_,(r,_,_)) <- entries]
        aliases = [(source,i) | (i,_,(_,Just source,_)) <- entries]
    checkBindings bindings aliases ranges
    scheduled <- scheduleProjections [bind a | (_,_,(_,_,a)) <- entries]
    let steps = map lower scheduled
    return (\pos trace -> mapM_ (\step -> step pos trace) steps)
  where
    unpack (Task i ds a) = (i,ds,a)
    unpack (EffectTask i ds a) = (i,ds,a)
    buf = physical buffers
    bind (Compute a) = Compute a
    bind (Project i width input (Projection name n weight dst) a) =
        Project i width (buf input) (Projection name n weight (buf dst)) a
    lower (Left a) = a
    lower (Right (group,traces)) = \pos trace -> do
        runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
        mapM_ (\a -> a pos trace) traces
