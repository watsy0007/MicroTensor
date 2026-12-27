-- | Graph reachability and use-count analysis.
module Runtime.Dependency (useCounts, reachable) where

import Data.List (foldl', group, sort)
import qualified NodeIndex as I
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
    snd (foldl' step (foldl' mark slots outputs,[]) (reverse nodes))
  where
    -- Model tasks may have unordered IDs and external dependencies.
    slots = I.index [(i,False) | i <- sort (map identity nodes)]
    mark needed i = case I.findIndex i needed of
        Just False -> I.replace i True needed
        _ -> needed
    step (needed, kept) node
        | I.findIndex (identity node) needed == Just True =
            let next = foldl' mark needed (dependencies node)
            in next `seq` (next,node:kept)
        | otherwise = (needed,kept)
