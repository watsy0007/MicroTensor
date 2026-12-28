-- | Shape-specialized attention DAG. Weights, layer, buffers and the live
-- token position are bound later. Prefix is one ordered model effect.
module Compiler.Attention (Template, Op(..), compile, tasks, output, capacity) where

import Attention (dynamicAttention)
import qualified Compiler.Plan as P
import Compiler.Weights (linearShape)
import Control.Monad (unless)
import GGUF.Architecture (ModelSpec(..), Architecture(..))
import Model.AttentionExpression
import Runtime.ModelPlan
import Runtime.PlanBuilder
import qualified Runtime.Plan as R
import qualified Tensor as T

data Weight = Norm | Matrix AttentionProjection | Scale AttentionProjection

data Op = Normalize | Project AttentionProjection Integer Integer
        | HeadNorm AttentionProjection Integer | Rotate Integer
        | Prefix | Residual deriving (Eq,Show)
data Template = Template Integer T.NodeId [Task Op]
capacity :: Template -> Integer
capacity (Template n _ _) = n
output :: Template -> T.NodeId
output (Template _ i _) = i
tasks :: Template -> [Task Op]
tasks (Template _ _ ts) = ts

-- The logical cache is [capacity,kvHeads,headDim]. Recognize only the
-- single-query chain with one shared extent, never allocate its score arena.
prefix :: Int -> Int -> Int -> Int -> Either String ()
prefix cap h j k = do
    p <- P.compile $ do
        q <- T.external [1,h,k] 0
        keys <- T.external [cap,j,k] 1
        values <- T.external [cap,j,k] 2
        extent <- T.external [] 3
        dynamicAttention extent q keys values
    let R.Plan _ ts _ outs _ = p
    case (map fst ts,outs) of
        ([R.Plain (T.Node q _ (T.External 0)),R.Plain (T.Node keys _ (T.External 1)),
          R.Plain (T.Node values _ (T.External 2)),R.Plain (T.Node n _ (T.External 3)),
          R.Plain (T.Node a sa (T.PrefixScores x y n1)),
          R.Plain (T.Node b sb (T.PrefixSoftmax z n2)),
          R.Plain (T.Node c sc (T.PrefixValues u v n3))],[out])
            | x == q && y == keys && z == a && u == b && v == values && c == T.nodeId out
              && all (==n) [n1,n2,n3] && sa == [h,cap] && sb == sa && sc == [1,h,k] -> Right ()
        _ -> Left "attention: unsupported prefix graph"

compile :: ModelSpec -> Either String Template
compile s = do
    let d = embeddingDim s
        h = heads s
        j = kvHeads s
        k = headDim s
        cap = context s
        finite x = x > 0 && not (isInfinite x)
        limit = toInteger (maxBound :: Int) `div` 4
    unless (all (>0) [d,h,j,k,cap,blocks s] && even k && h `mod` j == 0
        && finite (epsilon s) && finite (ropeTheta s)
        && (architecture s /= Llama || h*k == d)
        && all (<=limit) [d*h*k,cap*j*k,cap*h]) (Left "attention: invalid geometry")
    prefix (fromInteger cap) (fromInteger h) (fromInteger j) (fromInteger k)
    let invalid = Build (\_ _ -> Left "attention: invalid weight role")
        normalize Norm src = emit [src] Normalize
        normalize _ _ = invalid
        headNorm rows (Scale role) src = emit [src] (HeadNorm role rows)
        headNorm _ _ _ = invalid
        project kind weight src = do
            let (cols,rows) = case kind of
                    Query -> (d,h*k)
                    Key -> (d,j*k)
                    Value -> (d,j*k)
                    Output -> (h*k,d)
            (width,n) <- Build (\i ts -> do
                case weight of
                    Matrix role | role == kind -> return ()
                    _ -> Left "attention: invalid projection role"
                dims <- linearShape cols rows
                return (dims,i,ts))
            emit [src] (Project kind width n)
        algebra = AttentionOps normalize project headNorm
            (\rows src -> emit [src] (Rotate rows))
            (\q key v -> emitEffect [q,key,v] Prefix)
            (\x y -> emit [x,y] Residual)
        norms = if architecture s == Qwen3 then Just (Scale Query,Scale Key) else Nothing
        Build build = expressAttention algebra h j Norm (Matrix Query) (Matrix Key) (Matrix Value) (Matrix Output) norms 0
    (out,_,rev) <- build 1 []
    live <- liveTasks [0] [out] (reverse rev)
    return (Template cap out live)
