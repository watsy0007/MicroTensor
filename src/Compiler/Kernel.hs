module Compiler.Kernel where
import Tensor hiding (Unary, Binary)
import qualified Tensor as T
import qualified Runtime.Plan as P
import Data.List (nub)

data Index = Linear | Constant Int | AddI Index Index | MulI Index Int
           | DivI Index Int | ModI Index Int deriving (Eq, Show)
data Scalar = Read Int Index | Unary T.Unary Scalar | Binary T.Binary Scalar Scalar
    deriving (Eq, Show)
data Kernel = Kernel Int [NodeId] Scalar deriving (Eq, Show)

strides :: Shape -> [Int]
strides = tail . scanr (*) 1

lowerTask :: [(NodeId,P.View)] -> P.Task -> Either String Kernel
lowerTask env (P.Fused _ s e) = do
    body <- lower e
    return (Kernel (numel s) slots body)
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
                    ix = if bs == strides s then Linear else foldl AddI (Constant 0)
                         [MulI (ModI (DivI Linear q) d) k | (d,q,k) <- zip3 s (strides s) bs, k /= 0, d /= 1]
                return (Read (length (takeWhile (/= a) slots)) ix)
        Nothing -> Left "missing kernel view"
    lower (P.U u a) = fmap (Unary u) (lower a)
    lower (P.B b a c) = do x <- lower a; y <- lower c; return (Binary b x y)
lowerTask _ _ = Left "not a fused task"
