-- | Differentiate a scalar function of one tensor.
module MicroTensor.Autodiff (grad, valueAndGrad) where

import Expr (Expr(GradE), lower, lowerBody, differentiate)
import CPU (runCPUMany)

-- | A composable gradient expression with the same shape as the argument.
grad :: (Expr -> Expr) -> Expr -> Expr
grad f x = GradE x f

-- | Evaluate a scalar loss and its flat row-major gradient in one CPU graph.
valueAndGrad :: (Expr -> Expr) -> Expr -> IO (Either String (Float, [Float]))
valueAndGrad f x = do
    result <- runCPUMany (do
        source <- lower x
        (loss, dx) <- differentiate source (lowerBody 0 [] f)
        return [loss, dx])
    return (case result of
        Left e -> Left e
        Right [[value], ds] -> Right (value, ds)
        Right _ -> Left "valueAndGrad: invalid outputs")
