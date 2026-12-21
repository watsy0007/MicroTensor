-- | Shared C/MSL expression rendering. Backend modules own loops and ABI.
module Compiler.CodeGen (scalar, arity, reductionIdentity) where
import Compiler.Kernel
import qualified Tensor as T

-- Number of input slots required by a scalar expression (zero-based reads).
arity :: Scalar -> Int
arity Acc = 0
arity (Read a _) = a+1
arity (Unary _ a) = arity a
arity (Binary _ a b) = max (arity a) (arity b)

reductionIdentity :: Reduce -> String
reductionIdentity ReduceSum = "0.0f"
reductionIdentity ReduceMax = "-INFINITY"

-- True selects Metal math function names; False selects C float functions.
scalar :: Bool -> Scalar -> String
scalar _ Acc = "acc"
scalar metal (Read a ix) = "a" ++ show a ++ "[" ++ index ix ++ "]"
scalar metal (Unary T.Neg a) = "(-" ++ scalar metal a ++ ")"
scalar metal (Unary u a) = (case u of T.Exp -> if metal then "exp" else "expf"; T.Log -> if metal then "log" else "logf"; T.Sqrt -> if metal then "sqrt" else "sqrtf"; T.Neg -> error "neg") ++ "(" ++ scalar metal a ++ ")"
scalar metal (Binary b a c) = "(" ++ scalar metal a ++ (case b of T.Add -> "+"; T.Sub -> "-"; T.Mul -> "*"; T.Div -> "/") ++ scalar metal c ++ ")"
index :: Index -> String
index Linear = "i"
index ReduceIndex = "j"
index (Constant n) = show n
index (AddI a b) = "(" ++ index a ++ "+" ++ index b ++ ")"
index (MulI a n) = "(" ++ index a ++ "*" ++ show n ++ ")"
index (DivI a n) = "(" ++ index a ++ "/" ++ show n ++ ")"
index (ModI a n) = "(" ++ index a ++ "%" ++ show n ++ ")"
