-- | Reverse mode over the logical DAG, before CSE and storage planning.
module Autodiff (grad, gradients, vjp) where

import Tensor
import Data.List (foldl')
import NodeIndex (index, findIndex, replace)
import Control.Monad (foldM)

grad :: Tensor -> Tensor -> Graph Tensor
grad loss x = fmap head (gradients loss [x])

gradients :: Tensor -> [Tensor] -> Graph [Tensor]
gradients loss xs = do
    check (null (shape loss)) "gradients requires a scalar loss"
    one <- scalar 1
    vjp loss one xs

-- | J(y)^T seed. Requested handles may include intermediates or repeats.
vjp :: Tensor -> Tensor -> [Tensor] -> Graph [Tensor]
vjp y seed xs = do
    check (shape seed == shape y) "vjp seed shape mismatch"
    tape <- graphTape (y:seed:xs)
    -- graphTape is newest first. Build fixed-key indices in ascending order.
    let forward = reverse tape
        refs = index [(nodeId t,t) | (t,_) <- forward]
        slots x = index [(nodeId t,x) | (t,_) <- forward]
        targets = foldl' (\m t -> replace (nodeId t) True m) (slots False) xs
        mark m (t,op)
            | any (\i -> findIndex i m == Just True) (opRefs op) =
                replace (nodeId t) True m
            | otherwise = m
        active = foldl' mark targets forward
        needed i = findIndex i active == Just True
        get i = case findIndex i refs of
            Just x -> x
            Nothing -> error "invalid graph tape"
        adjoint i env = case findIndex i env of
            Just d -> d
            Nothing -> error "invalid adjoint slot"
        step env (t,op) = case adjoint (nodeId t) env of
            Just d | any needed (opRefs op) ->
                foldM accumulate env (pull get t op d)
            _ -> return env
        accumulate env (i,build)
            | not (needed i) = return env
            | otherwise = do
                dx <- build >>= sumTo (shape (get i))
                total <- case adjoint i env of
                    Nothing -> return dx
                    Just old -> add old dx
                return (replace i (Just total) env)
    let initial = replace (nodeId y) (Just seed) (slots Nothing)
    result <- foldM step initial tape
    mapM (\x -> case adjoint (nodeId x) result of
        Just dx -> return dx
        Nothing -> fill (shape x) 0) xs

-- Reduction keeps dimensions. Remove padded leading axes only at the end.
sumTo :: Shape -> Tensor -> Graph Tensor
sumTo target d
    | shape d == target = return d
    | otherwise = do
        let padded = replicate (length (shape d) - length target) 1 ++ target
            axes = [i | (i,(a,b)) <- zip [0..] (zip padded (shape d)), a == 1, b /= 1]
        check (broadcastShape target (shape d) == Right (shape d)) "invalid adjoint shape"
        foldM (flip sumAlong) d axes >>= reshape target

transposeLast :: Tensor -> Graph Tensor
transposeLast t = permute ([0..i-1] ++ [i+1,i]) t
  where i = length (shape t) - 2

pull :: (NodeId -> Tensor) -> Tensor -> Op -> Tensor -> [(NodeId, Graph Tensor)]
pull get y op d = case op of
    Unary Neg a -> [(a,neg d)]
    Unary Exp a -> [(a,mul d y)]
    Unary Log a -> [(a,divide d (get a))]
    Unary Sqrt a -> [(a,add y y >>= divide d)]
    Binary Add a b -> [(a,return d),(b,return d)]
    Binary Sub a b -> [(a,return d),(b,neg d)]
    Binary Mul a b -> [(a,mul d (get b)),(b,mul d (get a))]
    Binary Div a b -> [(a,divide d (get b)),(b,mul d y >>= (\t -> divide t (get b)) >>= neg)]
    Reshape a -> [(a,reshape (shape (get a)) d)]
    Expand a -> [(a,return d)]
    Permute axes a ->
        let inverse = [j | i <- [0..length axes-1], (j,k) <- zip [0..] axes, k == i]
        in [(a,permute inverse d)]
    -- A common offset cancels exactly in softmax and log-softmax,
    -- including at ties. Ordinary maximum remains unsupported.
    ShiftMaximum _ _ -> []
    Sum _ a -> [(a,expand (shape (get a)) d)]
    MatMul a b -> [(a,transposeLast (get b) >>= batchMatmul d),
                   (b,transposeLast (get a) >>= (\t -> batchMatmul t d))]
    GatherRows a ids -> [(a,scatterRows (head (shape (get a))) d (get ids)),
                         (ids,failGraph "embedding IDs are discrete")]
    ScatterRows _ a ids -> [(a,embedding d (get ids)),
                            (ids,failGraph "embedding IDs are discrete")]
    _ -> [(i,failGraph ("unsupported derivative: " ++ show op)) | i <- opRefs op]
