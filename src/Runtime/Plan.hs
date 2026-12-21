-- | Tensor execution IR: fused expressions, reduction tasks, physical views and allocation plan.
module Runtime.Plan (Expr(..), ReduceOp(..), Task(..), View(..), Plan(..)) where
import Tensor
data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data ReduceOp = SumRows | MaxRows deriving (Eq, Show)
data Task = Plain Node | Fused NodeId Shape Expr
          | Reduced NodeId Shape ReduceOp Int Expr
          | RowFused NodeId Shape ReduceOp Int Expr NodeId Expr
-- Storage root, element offset, logical shape, element strides.
data View = View NodeId Int Shape [Int] deriving (Show)
data Plan = Plan Int [(Task,Int)] [(NodeId,View)] [Tensor] [NodeId]
