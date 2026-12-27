-- | Live-range and workspace allocation helpers.
module Runtime.Memory (LiveRange(..), liveRanges, allocateSlot, planWorkspace) where

import Tensor (NodeId)
import Data.List (foldl', sort)

-- Positions are inclusive: a consumer and its output overlap at that step.
data LiveRange = LiveRange NodeId Int Int deriving (Eq,Show)

-- Requires a validated, topologically ordered, reachable DAG.
-- External inputs are born at zero; exported values survive the final step.
liveRanges :: [NodeId] -> [NodeId] -> [(NodeId,[NodeId])] -> [LiveRange]
liveRanges inputs outputs nodes =
    [LiveRange i first (maximum (first : [j | (j,(_,ds)) <- numbered, i `elem` ds]
        ++ [length nodes+1 | i `elem` outputs]))
    | (i,first) <- [(i,0) | i <- inputs] ++ [(i,j) | (j,(i,_)) <- numbered]]
  where numbered = zip [1..] nodes

-- Existing StorageCPU first-fit policy. Units are caller-defined elements.
allocateSlot :: Int -> [(Int,Int,Int)] -> Int -> Int -> Int
    -> (Int,Int,[(Int,Int,Int)])
allocateSlot total slots first last n =
    case takeFit slots of
        Nothing -> (total,total+n,(total,n,last):slots)
        Just (o,c,rest) -> (o,total,(o,c,last):rest)
  where
    -- Offsets are unique. Promote the first fit, sharing the untouched
    -- suffix. A miss reuses the original list without a pending filter.
    takeFit [] = Nothing
    takeFit (slot@(o,c,end):rest)
        | end < first && c >= n = Just (o,c,rest)
        | otherwise = case takeFit rest of
            Nothing -> Nothing
            Just (p,q,xs) -> Just (p,q,slot:xs)

-- Independent temporary values only, in birth order. External/aliased values
-- must be excluded or resolved to storage roots by the caller.
planWorkspace :: [(LiveRange,Int)] -> Either String (Int,[(NodeId,Int)])
planWorkspace values
    | any invalid values = Left "workspace: invalid range or size"
    | not (ordered values) = Left "workspace: invalid birth order"
    | not (increasing ids || increasing (sort ids)) = Left "workspace: duplicate value"
    | sum [toInteger n | (_,n) <- values] > toInteger (maxBound :: Int) = Left "workspace: overflow"
    | otherwise = let (total,_,placed) = foldl' place (0,[],[]) values
                  in Right (total,reverse placed)
  where
    invalid (LiveRange _ first last,n) = first < 0 || last < first || n <= 0
    ordered ((LiveRange _ a _,_):rest@((LiveRange _ b _,_):_)) = a <= b && ordered rest
    ordered _ = True
    -- IDs usually follow emission order. Only sort the validation keys
    -- for other callers, never reorder equal-birth intervals.
    ids = [i | (LiveRange i _ _,_) <- values]
    increasing (a:rest@(b:_)) = a < b && increasing rest
    increasing _ = True
    place (total,slots,placed) (LiveRange i first last,n) =
        let (o,newTotal,newSlots) = allocateSlot total slots first last n
        in (newTotal,newSlots,(i,o):placed)
