-- | A read-only weight keeps its logical axes and physical block layout together.
-- Planning never borrows the payload. A weighted plan is not a Float CPU plan.
module Compiler.Weights
    ( Weight, weight, weightShape, weightLayout, weightResource
    , WeightedPlan, compileWeights, activeWeights, weightOutputs, workspaceElements
    ) where

import qualified Compiler.Plan as P
import Runtime.Plan (Plan(..), Task(..), forcePlan, outputShapes, arenaElements)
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
