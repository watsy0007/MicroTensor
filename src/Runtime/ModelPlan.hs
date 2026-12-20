module Runtime.ModelPlan (Task(..), compileTasks, liveTasks) where

import Tensor (NodeId)
import Runtime.Dependency (reachable)

data Task a = Task NodeId [NodeId] a

-- Inputs are external values; tasks must be in topological order.
-- All effects that must execute must be dependencies of an output.
compileTasks :: [NodeId] -> [NodeId] -> [Task a] -> Either String [a]
compileTasks inputs outputs tasks = do
    live <- liveTasks inputs outputs tasks
    return [action | Task _ _ action <- live]

liveTasks :: [NodeId] -> [NodeId] -> [Task a] -> Either String [Task a]
liveTasks inputs outputs tasks = do
    if unique inputs then return () else Left "plan: duplicate input"
    validate inputs tasks
    return (reachable identity deps outputs tasks)
  where
    unique [] = True
    unique (x:xs) = not (x `elem` xs) && unique xs
    identity (Task i _ _) = i
    deps (Task _ ds _) = ds
    validate seen [] =
        if all (`elem` seen) outputs then Right () else Left "plan: unknown output"
    validate seen (Task i ds _:rest)
        | i `elem` seen = Left "plan: duplicate producer"
        | not (all (`elem` seen) ds) = Left "plan: invalid dependency order"
        | otherwise = validate (i:seen) rest
