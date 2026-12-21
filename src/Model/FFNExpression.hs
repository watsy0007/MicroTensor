-- | Backend-independent feed-forward expression parameterized by its operation interpreter.
module Model.FFNExpression (FFNOps(..), expressFFN) where

-- One mathematical expression; projection grouping belongs to the scheduler.
data FFNOps m v w p = FFNOps
    { normalizeFFN :: w -> v -> m v
    , projectFFN :: p -> v -> m v
    , activateFFN :: v -> v -> m v
    , residualFFN :: v -> v -> m v
    }

expressFFN :: Monad m => FFNOps m v w p -> w -> p -> p -> p -> v -> m v
expressFFN ops norm gate up down x = do
    normalized <- normalizeFFN ops norm x
    gateValue <- projectFFN ops gate normalized
    upValue <- projectFFN ops up normalized
    hidden <- activateFFN ops gateValue upValue
    output <- projectFFN ops down hidden
    residualFFN ops x output
