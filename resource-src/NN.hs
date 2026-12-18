module NN where
import Tensor

softmax :: Int -> Tensor -> Graph Tensor
softmax axis x = do
    m <- maxAlong axis x
    z <- sub x m >>= expT
    d <- sumAlong axis z
    divide z d


silu :: Tensor -> Graph Tensor
silu x = do
    e <- neg x >>= expT
    one <- scalar 1
    d <- add one e
    divide x d

rmsnorm :: Float -> Tensor -> Tensor -> Graph Tensor
rmsnorm eps w x = do
    xx <- mul x x
    m <- meanAlong (-1) xx
    e <- scalar eps
    d <- add m e >>= sqrtT
    y <- divide x d
    mul w y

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
    gate <- linear w1 x >>= silu
    up <- linear w3 x
    mul gate up >>= linear w2
