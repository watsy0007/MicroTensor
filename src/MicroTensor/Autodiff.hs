-- | Differentiate a scalar function of one tensor.
module MicroTensor.Autodiff (grad, valueAndGrad) where

import Expr (Expr(Ref, DeferredE), lower)
import Tensor (Tensor, Graph, shape, reshape)
import qualified Autodiff as AD
import CPU (runCPUMany)

-- Give the bound argument its own node even when x is an existing Ref
-- captured by a nested function. Lower the body in a fresh sharing scope.
differentiate :: (Expr -> Expr) -> Expr -> Graph (Tensor, Tensor)
differentiate f x = do
    source <- lower x
    arg <- reshape (shape source) source
    loss <- lower (f (Ref arg))
    dx <- AD.grad loss arg
    return (loss, dx)

-- | A composable gradient expression with the same shape as the argument.
grad :: (Expr -> Expr) -> Expr -> Expr
grad f x = DeferredE (fmap snd (differentiate f x))

-- | Evaluate a scalar loss and its flat row-major gradient in one CPU graph.
valueAndGrad :: (Expr -> Expr) -> Expr -> IO (Either String (Float, [Float]))
valueAndGrad f x = do
    result <- runCPUMany (do
        (loss, dx) <- differentiate f x
        return [loss, dx])
    return (case result of
        Left e -> Left e
        Right [[value], ds] -> Right (value, ds)
        Right _ -> Left "valueAndGrad: invalid outputs")
