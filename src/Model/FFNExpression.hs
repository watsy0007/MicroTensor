module Model.FFNExpression (FFNOps(..), expressFFN) where

-- One model expression, interpreted by the tensor compiler or a backend
-- plan builder. The paired projection exposes shared activation preparation.
data FFNOps m v w = FFNOps
    { normalizeFFN :: w -> v -> m v
    , projectPairFFN :: w -> w -> v -> m (v,v)
    , activateFFN :: v -> v -> m v
    , projectDownFFN :: w -> v -> m v
    , residualFFN :: v -> v -> m v
    }

expressFFN :: Monad m => FFNOps m v w -> w -> w -> w -> w -> v -> m v
expressFFN ops norm gate up down x = do
    z <- normalizeFFN ops norm x
    (g,u) <- projectPairFFN ops gate up z
    h <- activateFFN ops g u
    y <- projectDownFFN ops down h
    residualFFN ops x y
