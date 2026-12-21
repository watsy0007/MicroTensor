-- | Lower fused plan tasks into scalar/index kernels. Launch extent counts elements for pointwise kernels and rows for reductions.
module Compiler.Kernel where
import Tensor hiding (Unary, Binary)
import qualified Tensor as T
import qualified Runtime.Plan as P
import Data.List (nub)

-- Index expressions are in FP32 elements, relative to a bound view origin.
data Index = ReduceIndex | Linear | Constant Int | AddI Index Index | MulI Index Int
           | DivI Index Int | ModI Index Int deriving (Eq, Show)
data Scalar = Acc | Read Int Index | Unary T.Unary Scalar | Binary T.Binary Scalar Scalar
    deriving (Eq, Show)
data Reduce = ReduceSum | ReduceMax deriving (Eq, Show)
data Kernel = Kernel Scalar | Reduction Reduce Int Scalar | RowFusion Reduce Int Scalar Scalar deriving (Eq, Show)
-- Extent, ordered input node slots, and kernel body.
data Launch = Launch Int [NodeId] Kernel deriving (Eq, Show)

addI (Constant 0) x = x
addI x (Constant 0) = x
addI x y = AddI x y
mulI _ 0 = Constant 0
mulI x 1 = x
mulI x n = MulI x n
divI x 1 = x
divI x n = DivI x n
modI _ 1 = Constant 0
modI x n = ModI x n

strides :: Shape -> [Int]
strides = tail . scanr (*) 1

-- Map a linear output element to the input view, relative to its origin.
-- Broadcast axes have zero stride. The first coordinate needs no modulo
-- because the launch extent already bounds the linear index.
viewIndex :: Shape -> [Int] -> Index
viewIndex outputShape inputStrides
    | inputStrides == strides outputShape = Linear
    | otherwise = foldl addI (Constant 0)
        [ mulI (coordinate axis dimension outputStride) inputStride
        | (axis,(dimension,outputStride,inputStride)) <-
            zip [0::Int ..] (zip3 outputShape (strides outputShape) inputStrides)
        , inputStride /= 0, dimension /= 1 ]
  where
    coordinate 0 _ stride = divI Linear stride
    coordinate _ dimension stride = modI (divI Linear stride) dimension

-- First occurrence determines the generated kernel ID on both backends.
uniqueKernels :: [Launch] -> [Kernel]
uniqueKernels launches = nub [kernel | Launch _ _ kernel <- launches]

lowerTask :: [(NodeId,P.View)] -> P.Task -> Either String Launch
lowerTask env (P.Fused _ s e) = do
    body <- lower e
    return (Launch (numel s) slots (Kernel body))
  where
    slots = nub (leaves e)
    leaves (P.Load a) = [a]
    leaves (P.U _ a) = leaves a
    leaves (P.B _ a b) = leaves a ++ leaves b
    lower (P.Load a) = case lookup a env of
        Just (P.View _ _ sh st) -> do
            target <- broadcastShape s sh
            if target /= s || length sh /= length st then Left "invalid kernel layout" else do
                let bs = replicate (length s - length sh) 0 ++ zipWith (\d k -> if d == 1 then 0 else k) sh st
                    ix = viewIndex s bs
                return (Read (length (takeWhile (/= a) slots)) ix)
        Nothing -> Left "missing kernel view"
    lower (P.U u a) = fmap (Unary u) (lower a)
    lower (P.B b a c) = do x <- lower a; y <- lower c; return (Binary b x y)
lowerTask env (P.Reduced _ [rows,1] op d e) = lowerReduction (reduceOp op) rows d env e
lowerTask env (P.RowFused _ [rows,cols] op d e r ep)
    | cols == d = lowerRowFusion (reduceOp op) rows d env e r ep
lowerTask _ _ = Left "not a fused task"

reduceOp P.SumRows = ReduceSum
reduceOp P.MaxRows = ReduceMax

-- Last-axis reduction over a logical [rows, cols] expression.
-- Slots are already bound to view origins, as in elementwise launches.
lowerReduction :: Reduce -> Int -> Int -> [(NodeId,P.View)] -> P.Expr -> Either String Launch
lowerReduction op rows cols env expr
    | rows <= 0 || cols <= 0 = Left "empty reduction"
    | otherwise = do
        launch <- lowerTask env (P.Fused 0 [rows,cols] expr)
        case launch of
            Launch _ slots (Kernel body) -> return (Launch rows slots (Reduction op cols (mapScalar body)))
            _ -> Left "unexpected reduction"
  where
    mapScalar Acc = Acc
    mapScalar (Read a ix) = Read a (mapIndex ix)
    mapScalar (Unary u a) = Unary u (mapScalar a)
    mapScalar (Binary b a c) = Binary b (mapScalar a) (mapScalar c)
    mapIndex Linear = addI (mulI Linear cols) ReduceIndex
    mapIndex (AddI a b) = addI (mapIndex a) (mapIndex b)
    mapIndex (MulI a n) = mulI (mapIndex a) n
    mapIndex (DivI a n) = divI (mapIndex a) n
    mapIndex (ModI a n) = modI (mapIndex a) n
    mapIndex a = a

-- The synthetic reduction result is row-local and never allocated.
lowerRowFusion :: Reduce -> Int -> Int -> [(NodeId,P.View)] -> P.Expr -> NodeId -> P.Expr -> Either String Launch
lowerRowFusion op rows cols env producer result epilogue
    | result `elem` map fst env = Left "reduction placeholder collision"
    | otherwise = do
        r <- lowerReduction op rows cols env producer
        e <- lowerTask ((result,P.View result 0 [rows,1] [1,0]):env) (P.Fused 0 [rows,cols] epilogue)
        case (r,e) of
            (Launch _ rs (Reduction _ _ body), Launch _ es (Kernel tailExpr)) ->
                let slots = nub (rs ++ filter (/= result) es)
                    slot a = length (takeWhile (/= a) slots)
                    remap ids (Read a ix) = if ids !! a == result then Acc else Read (slot (ids !! a)) ix
                    remap ids (Unary u a) = Unary u (remap ids a)
                    remap ids (Binary b a c) = Binary b (remap ids a) (remap ids c)
                    remap _ Acc = Acc
                in return (Launch rows slots (RowFusion op cols (remap rs body) (remap es tailExpr)))
            _ -> Left "invalid row fusion"
