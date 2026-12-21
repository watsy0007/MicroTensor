-- | Neural-network formulas and shape-checked projections. Weights use [output,input] layout.
module NN where
import Tensor

import Prelude hiding (exp, sqrt, sum, maximum)
import Expr

-- SiLU(x) = x / (1 + exp(-x)).
siluE :: Expr -> Expr
siluE x = x / (1 + exp (-x))

-- Stable softmax: subtract the axis maximum before exponentiation.
softmaxE :: Int -> Expr -> Expr
softmaxE axis x =
    let z = exp (x - maximum axis x)
    in z / sum axis z

-- RMSNorm(x) = weight * (x / sqrt(mean(x^2) + epsilon)).
-- Preserve this parenthesization for strict floating-point parity.
rmsnormE :: Expr -> Expr -> Expr -> Expr
rmsnormE eps w x = w * (x / sqrt (mean (-1) (x * x) + eps))

swigluE :: Expr -> Expr -> Expr
swigluE g u = siluE g * u

softmax :: Int -> Tensor -> Graph Tensor
softmax axis = lower . softmaxE axis . Ref

silu :: Tensor -> Graph Tensor
silu = lower . siluE . Ref

rmsnorm :: Float -> Tensor -> Tensor -> Graph Tensor
rmsnorm eps w x = lower (rmsnormE (Lit eps) (Ref w) (Ref x))

-- LLama checkpoint convention: weights [out, in], activations [..., in].
linear :: Tensor -> Tensor -> Graph Tensor
linear w x = case (shape w, reverse (shape x)) of
    ([o,i], d:prefix) | i == d -> do
        a <- reshape [product prefix, i] x
        b <- transpose w
        y <- matmul a b
        reshape (reverse prefix ++ [o]) y
    _ -> failGraph "linear: incompatible shapes"

-- Reference gather via one-hot projection. No new IR or backend dependency.
-- Replace with a true gather before large-vocabulary inference.
embedding :: Tensor -> [Int] -> Graph Tensor
embedding w ids = case shape w of
    [v,d] -> do
        check (not (null ids) && all (\i -> i >= 0 && i < v) ids) "embedding: invalid token ids"
        check (validShape [length ids, v]) "embedding: overflowing selection"
        a <- input [length ids, v] [if i == j then 1 else 0 | i <- ids, j <- [0..v-1]]
        matmul a w
    _ -> failGraph "embedding: expected rank-2 weights"

-- W1 and W3 are [hidden,dim], W2 is [dim, hidden].
swiglu :: Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
swiglu w1 w2 w3 x = do
    check (shape w1 == shape w3) "swiglu: gate/up mismatch"
    case (shape w1, shape w2) of
        ([h,d], [o,k]) -> check (h == k && d == o) "swiglu: down mismatch"
        _ -> failGraph "swiglu: expected rank-2 weights"
    gate <- linear w1 x
    up <- linear w3 x
    lower (swigluE (Ref gate) (Ref up)) >>= linear w2
