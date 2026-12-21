-- | Graph reachability and use-count analysis.
module Runtime.Dependency (useCounts, reachable) where

import Data.List (foldl', group, sort)
import Tensor (NodeId)

-- Count edges, including repeated operands and each exported output.
useCounts :: [NodeId] -> [(NodeId,[NodeId])] -> [(NodeId,Int)]
useCounts outputs nodes =
    [(head xs,length xs) | xs <- group (sort (outputs ++ concatMap snd nodes))]

-- Precondition: unique identities, validated topological order, valid outputs.
-- Traverse backwards, retaining each reachable producer once in original order.
-- Dependencies may describe lowered tasks rather than original graph edges.
reachable :: (a -> NodeId) -> (a -> [NodeId]) -> [NodeId] -> [a] -> [a]
reachable identity dependencies outputs nodes =
    snd (foldl' step (outputs,[]) (reverse nodes))
  where
    step (needed, kept) node
        | identity node `elem` needed = (dependencies node ++ needed,node:kept)
        | otherwise = (needed,kept)
