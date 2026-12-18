module Expr where
import Tensor

data Expr = Ref Tensor | Lit Float | U Unary Expr | B Binary Expr Expr

instance Num Expr where
    (+) = B Add
    (-) = B Sub
    (*) = B Mul
    negate = U Neg
    fromInteger = Lit . fromInteger
    abs _ = error "Expr.abs unsupported"
    signum _ = error "Expr.signum unsupported"

instance Fractional Expr where
    (/) = B Div
    fromRational = Lit . fromRational

expE, sqrtE, logE :: Expr -> Expr
expE = U Exp
sqrtE = U Sqrt
logE = U Log

lower :: Expr -> Graph Tensor

lower (Ref t)       = return t
lower (Lit x)       = scalar x
lower (U op x)      = lower x >>= unary op
lower (B op x y)    = do a <- lower x; b <- lower y; binary op a b
-- Explicit sharing: lower once, then reuse Ref.
