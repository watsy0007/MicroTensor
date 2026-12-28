-- | A generated storage plan retains all plain tasks alongside kernel launches.
module Compiler.AOT (Program(..), compile, inputShape, outputShape, launches, lowerPlan) where

import Compiler.Kernel (Launch, lowerTask)
import Expr (Expr, lowerUnary)
import Runtime.Plan (Plan(..), Task(..), forcePlan, outputShapes)
import qualified Compiler.Plan as P
import Tensor (Shape, external)

data Program = Program Shape Shape Plan [Launch]

inputShape, outputShape :: Program -> Shape
inputShape (Program s _ _ _) = s
outputShape (Program _ s _ _) = s

launches :: Program -> [Launch]
launches (Program _ _ _ ks) = ks

lowerPlan :: Plan -> Either String [Launch]
lowerPlan (Plan _ tasks env _ _) =
    mapM (lowerTask env) [t | (t,_) <- tasks, generated t]
  where
    generated (Plain _) = False
    generated _ = True

compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = do
    plan <- P.compileGenerated (fmap (:[]) (external dims 0 >>= lowerUnary f))
    ks <- lowerPlan plan
    case outputShapes plan of
        [out] -> forcePlan plan `seq` return (Program dims out plan ks)
        _ -> Left "expected one generated output"
