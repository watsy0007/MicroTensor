-- | Tensor execution IR: fused expressions, reduction tasks, physical views and allocation plan.
module Runtime.Plan (Expr(..), ReduceOp(..), Task(..), View(..), Plan(..),
    forcePlan, compactWorkspace, alignWorkspace, arenaElements, kernelCount, inputSlots, outputShapes,
    tid, tshape, strides, broadcastSteps) where
import Tensor
import Data.List (foldl', group, groupBy, sort)
import NodeIndex (index, findIndex)
-- Fused expression leaves refer to graph nodes, not physical buffer slots.
data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data ReduceOp = SumRows | MaxRows deriving (Eq, Show)
-- Reduced: output node, shape, operation, row width, producer.
-- RowFused additionally binds a synthetic reduction node in the epilogue.
data Task = Plain Node | Fused NodeId Shape Expr
          | Reduced NodeId Shape ReduceOp Int Expr
          | RowFused NodeId Shape ReduceOp Int Expr NodeId Expr
-- Storage root, element offset, logical shape, element strides.
data View = View NodeId Int Shape [Int] deriving (Show)
-- Arena elements, tasks with offsets, resolved views, outputs, mutable inputs.
data Plan = Plan Int [(Task,Int)] [(NodeId,View)] [Tensor] [NodeId]

-- Force plan structure without serializing it or forcing input float payloads.
forcePlan :: Plan -> ()
forcePlan (Plan n ts env out mutable) = n `seq` foldl' (\z (t,o) -> forceTask t `seq` o `seq` z) () ts `seq` foldl' (\z (i,View r o s st) -> i `seq` r `seq` o `seq` ints s `seq` ints st `seq` z) () env `seq` foldl' (\z t -> nodeId t `seq` ints (shape t) `seq` z) () out `seq` ints mutable
  where
    ints = foldl' (\z x -> x `seq` z) ()
    forceTask (Plain (Node i s op)) = i `seq` ints s `seq` op `seq` ints (opRefs op)
    forceTask (Fused i s e) = i `seq` ints s `seq` expr e
    forceTask (Reduced i s op d e) = i `seq` ints s `seq` op `seq` d `seq` expr e
    forceTask (RowFused i s op d e r ep) = i `seq` ints s `seq` op `seq` d `seq` expr e `seq` r `seq` expr ep
    expr (Load i) = i `seq` ()
    expr (U u a) = u `seq` expr a
    expr (B b a c) = b `seq` expr a `seq` expr c

-- Only valid for fixed bindings that redirect every listed root and its
-- views. Keep each slot as large as its largest remaining temporary.
compactWorkspace :: [NodeId] -> Plan -> Plan
compactWorkspace bound plan@(Plan _ ts _ _ _) = relocate plan sizes
  where
    size (Plain (Node _ _ (Input _))) = 0
    size (Plain (Node _ _ (External _))) = 0
    size t | tid t `elem` bound = 0
           | otherwise = toInteger (numel (tshape t))
    slots = groupBy (\a b -> fst a == fst b) (sort [(o,size t) | (t,o) <- ts])
    sizes = [(fst (head xs),maximum (map snd xs)) | xs <- slots]

-- Pad existing physical slots to 64 floats without changing reuse or the
-- relative offset of a slice. Input and external roots have base zero.
alignWorkspace :: Plan -> Plan
alignWorkspace plan@(Plan n ts _ _ _) = relocate plan (zip starts sizes)
  where
    starts = map head (group (sort (0:n:map snd ts)))
    pad x = ((toInteger x + 63) `div` 64) * 64
    sizes = zipWith (\a b -> pad (b-a)) starts (tail starts) ++ [0]

relocate :: Plan -> [(Int,Integer)] -> Plan
relocate (Plan _ ts env out mutable) sizes
    | total > toInteger (maxBound :: Int) `div` 4 = error "workspace overflow"
    | otherwise = Plan (fromInteger total) [(t,move o) | (t,o) <- ts]
        [(i,shift v) | (i,v) <- env] out mutable
  where
    positions = scanl (+) 0 (map snd sizes)
    total = last positions
    mapping = index (zip (map fst sizes) (map fromInteger positions))
    move o = case findIndex o mapping of
        Just p -> p
        Nothing -> error "missing workspace slot"
    roots = index (sort [(tid t,o) | (t,o) <- ts])
    shift (View r o s st) = case findIndex r roots of
        Just base -> View r (move base + (o-base)) s st
        Nothing -> error "missing workspace root"

arenaElements :: Plan -> Int
arenaElements (Plan n _ _ _ _) = n
kernelCount :: Plan -> Int
kernelCount (Plan _ ts _ _ _) = length [() | (t,_) <- ts, case t of Plain (Node _ _ (Input _)) -> False; Plain (Node _ _ (External _)) -> False; _ -> True]
inputSlots :: Plan -> [(NodeId,Shape)]
inputSlots (Plan _ ts _ _ _) = [(tid t,tshape t) | (t,_) <- ts, Plain (Node _ _ (Input _)) <- [t]]

strides :: Shape -> [Int]
strides s = tail (scanr (*) 1 s)

tid :: Task -> NodeId
tid (Plain (Node i _ _)) = i
tid (Fused i _ _) = i
tid (Reduced i _ _ _ _) = i
tid (RowFused i _ _ _ _ _ _) = i

tshape :: Task -> Shape
tshape (Plain (Node _ s _)) = s
tshape (Fused _ s _) = s
tshape (Reduced _ s _ _ _) = s
tshape (RowFused _ s _ _ _ _ _) = s

-- Right-align source axes; missing and singleton axes broadcast with stride zero.
broadcastSteps :: Shape -> Shape -> [Int] -> [Int]
broadcastSteps target source st = let pad=length target-length source in replicate pad 0 ++ zipWith (\d k -> if d==1 then 0 else k) source st

outputShapes :: Plan -> [Shape]
outputShapes (Plan _ _ _ os _) = map shape os
