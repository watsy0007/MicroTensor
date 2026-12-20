module Model.AttentionPlan (AttentionPlan, prepareAttentionPlan, runAttentionPlan) where

import Model.AttentionExpression
import Model.Projection
import Model.TransformerTypes
import Runtime.ModelPlan
import Runtime.PlanBuilder
import GGUF.Architecture (ModelSpec(..))
import Tensor (NodeId)

newtype AttentionPlan b = AttentionPlan (Integer -> IO ())
data Bound b = Bound b NodeId

prepareAttentionPlan :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (AttentionPlan b)
prepareAttentionPlan s layer weights ops (TransformerBuffers x z w vb ab qb kb y _ _ _) = do
    if any (<= 0) [d,k,h,kh] || h `mod` kh /= 0
        then Left "attention: invalid dimensions" else return ()
    if epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "attention: invalid epsilon" else return ()
    let Build build = expressAttention algebra h kh
            (attnNorm weights) (attnQ weights) (attnK weights) (attnV weights)
            (attnOutput weights) (qkNorm weights) (Bound x 0)
    (Bound _ output,_,tasks) <- build 1 []
    live <- compileTasks [0] [output] (reverse tasks)
    scheduled <- scheduleProjections live
    let steps = map lower scheduled
    return (AttentionPlan (\pos -> mapM_ (\step -> step pos) steps))
  where
    d = embeddingDim s
    k = headDim s
    h = heads s
    kh = kvHeads s
    algebra = AttentionOps norm project headNorm rotate attend residual
    task ds dst action = do
        i <- emit ds (Compute action)
        return (Bound dst i)
    norm weight (Bound input prev) = task [prev] z (\_ -> do
        opReadWeight ops weight w
        opCopy ops d input z
        opRms ops d (epsilon s) w z)
    lower (Left action) = action
    lower (Right (group,actions)) = \pos -> do
        runProjectionGroup (opPrepare ops) (opProject ops layer pos) group
        mapM_ (\action -> action pos) actions
    project kind weight (Bound input prev) = do
        let (width,n,dst) = case kind of
                Query -> (d,h*k,qb)
                Key -> (d,kh*k,kb)
                Value -> (d,kh*k,vb)
                Output -> (h*k,d,y)
        i <- emit [prev] (Project prev width input
            (Projection (projectionName kind) n weight dst) (\_ -> return ()))
        return (Bound dst i)
    headNorm rows weight (Bound input prev) = task [prev] input (\_ -> do
        opReadWeight ops weight w
        opHeadNorm ops k rows (epsilon s) w input)
    rotate rows (Bound input prev) = task [prev] input (\pos -> opRotate ops s pos rows input)
    -- Atomic stateful intrinsic: cache append and prefix read are inseparable.
    -- Preserve the cache update even if the value output becomes dead.
    attend (Bound a i) (Bound b j) (Bound v l) = do
        n <- emitEffect [i,j,l] (Compute (\pos -> opAttention ops layer pos a b v ab))
        return (Bound ab n)
    residual (Bound input prev) (Bound output next) =
        task [prev,next] input (\_ -> opAdd ops d output input)

runAttentionPlan :: AttentionPlan b -> Integer -> IO ()
runAttentionPlan (AttentionPlan execute) = execute
