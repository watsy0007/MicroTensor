module Model.AttentionPlan (AttentionPlan, prepareAttentionPlan, runAttentionPlan) where

import Model.AttentionExpression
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
    let Build build = expressAttention algebra d (h*k) h kh
            (attnNorm weights) (attnQ weights) (attnK weights) (attnV weights)
            (attnOutput weights) (qkNorm weights) (Bound x 0)
    (Bound _ output,_,tasks) <- build 1 []
    steps <- compileTasks [0] [output] (reverse tasks)
    return (AttentionPlan (\pos -> mapM_ (\step -> step pos) steps))
  where
    d = embeddingDim s
    k = headDim s
    h = heads s
    kh = kvHeads s
    algebra = AttentionOps norm prepare project headNorm rotate attend residual
    task ds dst action = do
        i <- emit ds action
        return (Bound dst i)
    norm weight (Bound input prev) = task [prev] z (\_ -> do
        opReadWeight ops weight w
        opCopy ops d input z
        opRms ops d (epsilon s) w z)
    -- Preparation is a producer of a logical prepared value, not a new buffer.
    prepare n (Bound input prev) = task [prev] input (\_ -> opPrepare ops n input)
    project kind weight (Bound input prev) =
        let dst = case kind of
                Query -> qb
                Key -> kb
                Value -> vb
                Output -> y
        in task [prev] dst (\pos -> opProject ops layer pos (projectionName kind) weight input dst)
    headNorm rows weight (Bound input prev) = task [prev] input (\_ -> do
        opReadWeight ops weight w
        opHeadNorm ops k rows (epsilon s) w input)
    rotate rows (Bound input prev) = task [prev] input (\pos -> opRotate ops s pos rows input)
    -- Atomic stateful intrinsic: cache append and prefix read are inseparable.
    -- Its result is a mandatory dependency of the exported residual.
    attend (Bound a i) (Bound b j) (Bound v l) =
        task [i,j,l] ab (\pos -> opAttention ops layer pos a b v ab)
    residual (Bound input prev) (Bound output next) =
        task [prev,next] input (\_ -> opAdd ops d output input)

runAttentionPlan :: AttentionPlan b -> Integer -> IO ()
runAttentionPlan (AttentionPlan execute) = execute
