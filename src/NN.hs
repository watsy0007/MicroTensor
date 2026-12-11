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
