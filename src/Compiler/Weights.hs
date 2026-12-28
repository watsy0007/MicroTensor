-- | A read-only weight keeps its logical axes and physical block layout together.
-- Planning never borrows the payload. A weighted plan is not a Float CPU plan.
module Compiler.Weights
    ( Weight, weight, weightShape, weightLayout, weightResource
    , WeightedPlan, compileWeights, activeWeights, weightOutputs, workspaceElements
    , LinearPlan, lowerLinear, linearShape, compileLinear, bindLinear, linearDimensions, linearWeight
    ) where

import qualified Compiler.Plan as P
import Runtime.Plan (Plan(..), Task(..), View(..), forcePlan, outputShapes, arenaElements)
import Runtime.Storage
import Tensor
import Control.Monad (unless)

data Weight t a = Weight Shape (PhysicalLayout t) a

weightShape :: Weight t a -> Shape
weightShape (Weight s _ _) = s
weightLayout :: Weight t a -> PhysicalLayout t
weightLayout (Weight _ l _) = l
weightResource :: Weight t a -> a
weightResource (Weight _ _ a) = a

-- Dimensions are in logical row-major order. Check before narrowing to Int.
weight :: [Integer] -> PhysicalLayout t -> a -> Either String (Weight t a)
weight dims layout resource = do
    let width = rowWidth layout
        block = blockElements layout
        limit = toInteger (maxBound :: Int)
    unless (all (>0) dims && product dims <= limit `div` 4)
        (Left "weight: invalid logical size")
    unless (case dims of
        [d] -> d == width && rowCount layout == 1
        [r,d] -> d == width && rowCount layout == r
        _ -> False) (Left "weight: expected vector or matrix matching storage")
    unless (block > 0 && blockBytes layout > 0 && width `mod` block == 0
            && storageBytes layout <= limit) (Left "weight: invalid block layout")
    return (Weight (map fromInteger dims) layout resource)

-- External IDs survive CSE and view pruning. Keep only live weight resources.
-- Never expose a packed weight as a Ptr Float to StorageCPU.
data WeightedPlan t a = WeightedPlan Plan [(StorageId, Weight t a)]

activeWeights :: WeightedPlan t a -> [(StorageId, Weight t a)]
activeWeights (WeightedPlan _ ws) = ws
weightOutputs :: WeightedPlan t a -> [Shape]
weightOutputs (WeightedPlan p _) = outputShapes p
workspaceElements :: WeightedPlan t a -> Int
workspaceElements (WeightedPlan p _) = arenaElements p

-- Input slots precede weight slots. Reuse one argument for tied weights.
-- The callback receives all declared tensors, including unused parameters.
compileWeights :: [Shape] -> [Weight t a]
               -> ([Tensor] -> [Tensor] -> Graph [Tensor])
               -> Either String (WeightedPlan t a)
compileWeights inputs weights build = do
    let shapes = inputs ++ map weightShape weights
        slots = zip [0..] shapes
        resources = zip [length inputs..] weights
    plan <- P.compileMany $ do
        args <- mapM (\(k,s) -> external s k) slots
        let (xs,ws) = splitAt (length inputs) args
        build xs ws
    let Plan _ tasks _ _ _ = plan
        live = [(k,s) | (Plain (Node _ s (External k)),_) <- tasks]
    unless (all (\(k,s) -> lookup k slots == Just s) live)
        (Left "weight: undeclared or inconsistent external")
    let used = [(k,w) | (k,w) <- resources, k `elem` map fst live]
    forcePlan plan `seq` return (WeightedPlan plan used)

-- One dense activation and one unmodified [out,in] weight. View strides
-- describe logical elements only. Packed addressing belongs to the backend.
data LinearPlan t a = LinearPlan Int Int Int (Weight t a)

linearDimensions :: LinearPlan t a -> (Int,Int,Int)
linearDimensions (LinearPlan m k n _) = (m,k,n)
linearWeight :: LinearPlan t a -> Weight t a
linearWeight (LinearPlan _ _ _ w) = w

-- Bind a validated projection intrinsic without rebuilding its graph.
bindLinear :: Integer -> Integer -> Integer -> Weight t a -> Either String (LinearPlan t a)
bindLinear m k n w
    | m > 0 && map toInteger (weightShape w) == [n,k]
      && m * max k n <= toInteger (maxBound :: Int) `div` 4 =
        Right (LinearPlan (fromInteger m) (fromInteger k) (fromInteger n) w)
    | otherwise = Left "linear: incompatible intrinsic binding"

compileLinear :: Int -> Weight t a -> Either String (LinearPlan t a)
compileLinear m w = case weightShape w of
    [_,k] -> compileWeights [[m,k]] [w] build >>= lowerLinear
    _ -> Left "linear: expected matrix weight"
  where
    build [x] [a] = fmap (:[]) (linearProjection a x)
    build _ _ = failGraph "linear: invalid bindings"

-- Reject extra computation, sliced/offset operands and transposed outputs.
-- The right operand must be the logical transpose of the mapped matrix.
lowerLinear :: WeightedPlan t a -> Either String (LinearPlan t a)
lowerLinear (WeightedPlan plan [(slot,w)]) = do
    (m,k,n) <- matchLinear slot plan
    bindLinear m k n w
lowerLinear _ = Left "linear: expected one weight and one output"

-- Shape-only lowering for a shared one-row model projection. No physical
-- format is assumed; the GGUF backend binds the validated matrix later.
linearShape :: Integer -> Integer -> Either String (Integer,Integer)
linearShape k n = do
    unless (k > 0 && n > 0 && 4*k*n <= toInteger (maxBound :: Int))
        (Left "linear: invalid matrix dimensions")
    plan <- P.compile $ do
        x <- external [1,fromInteger k] 0
        w <- external [fromInteger n,fromInteger k] 1
        linearProjection w x
    (_,cols,rows) <- matchLinear 1 plan
    return (cols,rows)

matchLinear :: StorageId -> Plan -> Either String (Integer,Integer,Integer)
matchLinear slot (Plan _ tasks env [out] _) =
    case map fst tasks of
        [Plain (Node x [m,k] (External 0)), Plain (Node a [n,k'] (External key)),
         Plain (Node y dims (MatMul lhs rhs))] ->
            let matches i r s st = case lookup i env of
                    Just (View root 0 sh steps) -> root == r && sh == s && steps == st
                    _ -> False
            in if key == slot && slot == 1 && k == k' && dims == [m,n]
                  && matches lhs x [m,k] [k,1] && matches rhs a [k,n] [1,k]
                  && matches (nodeId out) y [m,n] [n,1]
               then Right (toInteger m,toInteger k,toInteger n)
               else Left "linear: unsupported layout or binding"
        _ -> Left "linear: expected one dense projection"
matchLinear _ _ = Left "linear: expected one output"
