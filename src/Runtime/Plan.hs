module Runtime.Plan (Expr(..), ReduceOp(..), Task(..), View(..), Plan(..)) where
import Tensor
data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data ReduceOp = SumRows | MaxRows deriving (Eq, Show)
data Task = Plain Node | Fused NodeId Shape Expr
          | Reduced NodeId Shape ReduceOp Int Expr
          | RowFused NodeId Shape ReduceOp Int Expr NodeId Expr
data View = View NodeId Int Shape [Int] deriving (Show)
data Plan = Plan Int [(Task,Int)] [(NodeId,View)] [Tensor] [NodeId]
