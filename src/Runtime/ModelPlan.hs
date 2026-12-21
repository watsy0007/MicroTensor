-- | Dependency-ordered model tasks, including observable effects that must survive dead-task elimination.
module Runtime.ModelPlan (Task(..), compileTasks, liveTasks) where

import Tensor (NodeId)
import Runtime.Dependency (reachable)

-- EffectTask is an observable operation even when its value is unused.
-- Its dependencies include any required state ordering edges.
data Task a = Task NodeId [NodeId] a
            | EffectTask NodeId [NodeId] a

-- Inputs are external values; tasks must be in topological order.
compileTasks :: [NodeId] -> [NodeId] -> [Task a] -> Either String [a]
compileTasks inputs outputs tasks = do
    live <- liveTasks inputs outputs tasks
    return (map action live)
  where
    action (Task _ _ a) = a
    action (EffectTask _ _ a) = a

liveTasks :: [NodeId] -> [NodeId] -> [Task a] -> Either String [Task a]
liveTasks inputs outputs tasks = do
    if unique inputs then return () else Left "plan: duplicate input"
    validate inputs tasks
    return (reachable identity deps (outputs ++ effects) tasks)
  where
    effects = [i | EffectTask i _ _ <- tasks]
    unique [] = True
    unique (x:xs) = not (x `elem` xs) && unique xs
    identity (Task i _ _) = i
    identity (EffectTask i _ _) = i
    deps (Task _ ds _) = ds
    deps (EffectTask _ ds _) = ds
    validate seen [] =
        if all (`elem` seen) outputs then Right () else Left "plan: unknown output"
    validate seen (t:rest)
        | identity t `elem` seen = Left "plan: duplicate producer"
        | not (all (`elem` seen) (deps t)) = Left "plan: invalid dependency order"
        | otherwise = validate (identity t:seen) rest
