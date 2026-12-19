module Runtime.Plan (Expr(..), Task(..), View(..), Plan(..)) where
import Tensor
data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data Task = Plain Node | Fused NodeId Shape Expr
data View = View NodeId Int Shape [Int] deriving (Show)
data Plan = Plan Int [(Task,Int)] [(NodeId,View)] [Tensor] [NodeId]
