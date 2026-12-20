module Model.AttentionPlan (AttentionPlan, prepareAttentionPlan, runAttentionPlan, buildAttention) where

import Model.AttentionExpression
import Model.Projection
import Model.TransformerTypes
import Runtime.PlanBuilder
import GGUF.Architecture (ModelSpec(..))
import Model.LayerGraph

newtype AttentionPlan b = AttentionPlan (Integer -> IO ())

prepareAttentionPlan :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (AttentionPlan b)
prepareAttentionPlan s layer weights ops buffers = do
    let Build build = buildAttention s layer weights ops buffers (\_ -> return ()) (Bound X 0)
    (Bound _ output,_,tasks) <- build 1 []
    execute <- compileGraph ops buffers layer output (reverse tasks)
    return (AttentionPlan (\pos -> execute pos (\_ _ _ -> return ())))

buildAttention :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> (Integer -> IO ()) -> Bound -> Build (Payload w b) Bound
buildAttention s layer weights ops buffers@(TransformerBuffers _ _ w _ _ _ _ _ _ _ _) after input = do
    Build (\i ts -> if any (<= 0) [d,k,h,kh] || h `mod` kh /= 0 || epsilon s <= 0 || isNaN (epsilon s) || isInfinite (epsilon s)
        then Left "attention: invalid configuration" else Right ((),i,ts))
    expressAttention algebra h kh (attnNorm weights) (attnQ weights) (attnK weights) (attnV weights)
        (attnOutput weights) (qkNorm weights) input
  where
    d = embeddingDim s
    k = headDim s
    h = heads s
    kh = kvHeads s
    algebra = AttentionOps norm project headNorm rotate attend residual
    buf = physical buffers
    task ds dst alias action = do
        i <- emit ds (dst,alias,Compute (\pos _ -> action pos))
        return (Bound dst i)
    norm weight (Bound input prev) = task [prev] Z Nothing (\_ -> do
        opReadWeight ops weight w
        opCopy ops d (buf input) (buf Z)
        opRms ops d (epsilon s) w (buf Z))
    project kind weight (Bound input prev) = do
        let (width,n,dst) = case kind of
                Query -> (d,h*k,Q)
                Key -> (d,kh*k,K)
                Value -> (d,kh*k,V)
                Output -> (h*k,d,Y)
        i <- emit [prev] (dst,Nothing,Project prev width input
            (Projection (projectionName kind) n weight dst) (\_ _ -> return ()))
        return (Bound dst i)
    headNorm rows weight (Bound input prev) = task [prev] input (Just prev) (\_ -> do
        opReadWeight ops weight w
        opHeadNorm ops k rows (epsilon s) w (buf input))
    rotate rows (Bound input prev) = task [prev] input (Just prev) (\pos -> opRotate ops s pos rows (buf input))
    -- Atomic stateful intrinsic: cache append and prefix read are inseparable.
    -- Preserve the cache update even if the value output becomes dead.
    attend (Bound a i) (Bound b j) (Bound v l) = do
        n <- emitEffect [i,j,l] (A,Nothing,Compute (\pos _ -> opAttention ops layer pos (buf a) (buf b) (buf v) (buf A)))
        return (Bound A n)
    residual (Bound input prev) (Bound output next) =
        task [prev,next] input (Just prev) (\pos -> do
            opAdd ops d (buf output) (buf input)
            after pos)

runAttentionPlan :: AttentionPlan b -> Integer -> IO ()
runAttentionPlan (AttentionPlan execute) = execute
