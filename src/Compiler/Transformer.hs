-- | Session-level schedule. Each block owns its KV update, so pruning the
-- output must retain all blocks even on intermediate prefill tokens.
module Compiler.Transformer (Template(..), Finish(..), compile) where

import Compiler.Weights (linearShape)
import Control.Monad (unless, foldM)
import GGUF.Architecture (ModelSpec(..))
import Runtime.ModelPlan (compileTasks)
import Runtime.PlanBuilder

data Finish = FinalNorm Integer Double | LMHead Integer Integer deriving (Eq,Show)
data Op a = Embed Integer | Block a | Finish Finish
data Template a = Template Integer [(Integer,a)] [Finish]

compile :: ModelSpec -> [(Integer,a)] -> Either String (Template a)
compile s layers = do
    let d = embeddingDim s
        n = vocabulary s
        eps = epsilon s
    unless (blocks s > 0 && map fst layers == [0..blocks s-1])
        (Left "transformer: missing or unordered layers")
    unless (context s > 0 && eps > 0 && not (isInfinite eps))
        (Left "transformer: invalid context or epsilon")
    (cols,rows) <- linearShape d n
    let Build build = do
            x <- emit [0] (Embed d)
            hidden <- foldM (\prev a -> emitEffect [prev] (Block a)) x layers
            z <- emit [hidden] (Finish (FinalNorm d eps))
            emit [z] (Finish (LMHead cols rows))
    (out,_,rev) <- build 1 []
    let tasks = reverse rev
    prefix <- compileTasks [0] [] tasks
    full <- compileTasks [0] [out] tasks
    case (prefix,drop (length prefix) full) of
        (Embed width:body,[Finish norm,Finish headOp]) -> do
            steps <- mapM block body
            unless (map fst steps == map fst layers) (Left "transformer: lost KV effect")
            return (Template width steps [norm,headOp])
        _ -> Left "transformer: invalid phase boundary"
  where
    block (Block a) = Right a
    block _ = Left "transformer: unexpected prefix operation"
