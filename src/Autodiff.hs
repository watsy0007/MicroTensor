-- | Reverse mode over the logical DAG, before CSE and storage planning.
module Autodiff (grad, gradients, vjp) where

import Tensor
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
    let refs = [(nodeId t,t) | (t,_) <- tape]
        wanted = map nodeId xs
        -- Mark descendants of requested nodes, then follow only paths
        -- reached by the reverse sweep. Constant branches need no adjoints.
        mark ids (t,op)
            | nodeId t `elem` wanted || any (`elem` ids) (opRefs op) = nodeId t:ids
            | otherwise = ids
        active = foldl mark [] (reverse tape)
        get i = case lookup i refs of
            Just x -> x
            Nothing -> error "invalid graph tape"
        step env (t,op) = case lookup (nodeId t) env of
            Just d | any (`elem` active) (opRefs op) ->
                foldM accumulate env (pull get t op d)
            _ -> return env
        accumulate env (i,build)
            | i `notElem` active = return env
            | otherwise = do
                dx <- build >>= sumTo (shape (get i))
                total <- case lookup i env of
                    Nothing -> return dx
                    Just old -> add old dx
                return ((i,total):env)
    result <- foldM step [(nodeId y,seed)] tape
    mapM (\x -> case lookup (nodeId x) result of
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
    Sum _ a -> [(a,expand (shape (get a)) d)]
    MatMul a b -> [(a,transpose (get b) >>= matmul d),
                   (b,transpose (get a) >>= (\t -> matmul t d))]
    _ -> [(i,failGraph ("unsupported derivative: " ++ show op)) | i <- opRefs op]
