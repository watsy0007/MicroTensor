module Model.AttentionPlan (AttentionPlan, prepareAttentionPlan, runAttentionPlan, checkPosition, buildAttention) where

import qualified Compiler.Attention as C
import Model.AttentionExpression
import Model.Projection
import Model.TransformerTypes
import Runtime.PlanBuilder
import Runtime.ModelPlan (Task(..))
import GGUF.Architecture (ModelSpec(..), Architecture(..))
import Model.LayerGraph

newtype AttentionPlan b = AttentionPlan (Integer -> IO ())

prepareAttentionPlan :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (AttentionPlan b)
prepareAttentionPlan s = let make = buildAttention s in \layer weights ops buffers -> do
    let Build build = make layer weights ops buffers (\_ -> return ()) (Bound X 0)
    (Bound _ output,_,tasks) <- build 1 []
    execute <- compileGraph ops buffers layer output (reverse tasks)
    return (AttentionPlan (\pos -> checkPosition s pos >> execute pos (\_ _ _ -> return ())))

-- Share one template across layers. Re-emit local dependencies into the
-- enclosing layer builder so an earlier KV effect remains ordered.
buildAttention :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> (Integer -> IO ()) -> Bound -> Build (Payload w b) Bound
buildAttention s = bind (C.compile s)
  where
    bind (Left err) _ _ _ _ _ _ = failure err
    bind (Right template) layer weights ops buffers after input
        | layer < 0 || layer >= blocks s = failure "attention: invalid layer"
        | hasNorm /= (architecture s == Qwen3) = failure "attention: head norm mismatch"
        | otherwise = lower template s layer weights ops buffers after input
      where hasNorm = case qkNorm weights of Just _ -> True; Nothing -> False

failure :: String -> Build a b
failure err = Build (\_ _ -> Left err)

lower :: C.Template -> ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> (Integer -> IO ()) -> Bound -> Build (Payload w b) Bound
lower template s layer weights ops buffers@(TransformerBuffers _ _ w _ _ _ _ _ _ _ _) after input =
    go [(0,input)] (C.tasks template)
  where
    d = embeddingDim s
    k = headDim s
    buf = physical buffers
    resolve env i = maybe (failure "attention: missing producer") return (lookup i env)
    go env [] = resolve env (C.output template)
    go env (t:rest) = do
        let (i,ds,op,effect) = case t of
                Task n deps a -> (n,deps,a,False)
                EffectTask n deps a -> (n,deps,a,True)
        args <- mapM (resolve env) ds
        result <- command effect op args
        go ((i,result):env) rest
    task ds dst alias action = do
        i <- emit ds (dst,alias,Compute (\pos _ -> action pos))
        return (Bound dst i)
    command False C.Normalize [Bound src prev] = task [prev] Z Nothing (\_ -> do
        opReadWeight ops (attnNorm weights) w
        opCopy ops d (buf src) (buf Z)
        opRms ops d (epsilon s) w (buf Z))
    command False (C.Project kind width n) [Bound src prev] = do
        let (weight,dst) = case kind of
                Query -> (attnQ weights,Q)
                Key -> (attnK weights,K)
                Value -> (attnV weights,V)
                Output -> (attnOutput weights,Y)
        i <- emit [prev] (dst,Nothing,Project prev width src
            (Projection (projectionName kind) n weight dst) (\_ _ -> return ()))
        return (Bound dst i)
    command False (C.HeadNorm role rows) [Bound src prev] = do
        weight <- case (role,qkNorm weights) of
            (Query,Just (q,_)) -> return q
            (Key,Just (_,key)) -> return key
            _ -> failure "attention: missing head norm"
        task [prev] src (Just prev) (\_ -> do
            opReadWeight ops weight w
            opHeadNorm ops k rows (epsilon s) w (buf src))
    command False (C.Rotate rows) [Bound src prev] =
        task [prev] src (Just prev) (\pos -> opRotate ops s pos rows (buf src))
    command True C.Prefix [Bound a i,Bound b j,Bound v l] = do
        n <- emitEffect [i,j,l] (A,Nothing,Compute (\pos _ ->
            opAttention ops layer pos (buf a) (buf b) (buf v) (buf A)))
        return (Bound A n)
    command False C.Residual [Bound src prev,Bound out next] =
        task [prev,next] src (Just prev) (\pos -> do
            opAdd ops d (buf out) (buf src)
            after pos)
    command _ _ _ = failure "attention: invalid template operation"

checkPosition :: ModelSpec -> Integer -> IO ()
checkPosition s pos
    | pos >= 0 && pos < context s = return ()
    | otherwise = ioError (userError "attention: position outside KV capacity")

runAttentionPlan :: AttentionPlan b -> Integer -> IO ()
runAttentionPlan (AttentionPlan execute) = execute
