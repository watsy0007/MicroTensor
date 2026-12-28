-- | Pure update rules. Each result refers only to the current bank or
-- a node in this step's graph. Storage and commit belong to Training.
module Optimizer (Optimizer(..), slots, update) where

import Control.Monad (unless, zipWithM)
import Expr (Expr(Ref,Lit), lower, sqrt)
import Prelude hiding (sqrt)
import Tensor (Shape, Graph, Tensor, failGraph)

data Optimizer
    = SGD Float
    | Momentum Float Float
    | Adam Float Float Float Float
    | AdamW Float Float Float Float Float
    deriving (Eq, Show)

-- All slots start at zero. Names are diagnostic labels in a separate
-- namespace, never visible to the user's loss.
slots :: Optimizer -> [(String,Shape)] -> Either String [(String,Shape)]
slots opt ps = case opt of
    SGD lr -> rate lr >> return []
    Momentum lr mu -> rate lr >> beta mu >> return (group "velocity/")
    Adam lr b1 b2 eps -> adaptive lr b1 b2 eps 0
    AdamW lr b1 b2 eps wd -> adaptive lr b1 b2 eps wd
  where
    group prefix = [(prefix ++ k,s) | (k,s) <- ps]
    positive x = x > 0 && not (isInfinite x)
    rate lr = unless (positive lr) (Left "optimizer: expected finite positive learning rate")
    beta b = unless (b >= 0 && b < 1) (Left "optimizer: expected coefficient in [0,1)")
    adaptive lr b1 b2 eps wd = do
        rate lr
        beta b1
        beta b2
        unless (positive eps) (Left "optimizer: expected finite positive epsilon")
        unless (wd >= 0 && not (isInfinite wd)) (Left "optimizer: invalid weight decay")
        return ([("correction1",[]),("correction2",[])] ++ group "m/" ++ group "v/")

-- Inputs and outputs use the same order: weights, then optimizer slots.
update :: Optimizer -> [Tensor] -> [Tensor] -> [Tensor] -> Graph [Tensor]
update opt ws ds state = case (opt,state) of
    (SGD lr,[]) -> descend lr ds
    (Momentum lr mu,vs) | length vs == n -> do
        next <- zipWithM (\v g -> lower (Lit mu * Ref v + Ref g)) vs ds
        params <- descend lr next
        return (params ++ next)
    (Adam lr b1 b2 eps,_) -> adaptive lr b1 b2 eps 0
    (AdamW lr b1 b2 eps wd,_) -> adaptive lr b1 b2 eps wd
    _ -> failGraph "optimizer: invalid state"
  where
    n = length ws
    descend lr = zipWithM (\w g -> lower (Ref w - Lit lr * Ref g)) ws
    -- c_t = 1 - beta^t. Two shared scalars avoid a per-weight step
    -- counter, exponentiation and subtraction of nearly equal powers.
    correction b c = lower (Lit b * Ref c + Lit (1-b))
    moment b old x = lower (Lit b * Ref old + Lit (1-b) * x)
    adaptive lr b1 b2 eps wd = case state of
        c1:c2:rest | length rest == 2*n -> do
            let (ms,vs) = splitAt n rest
            a <- correction b1 c1
            b <- correction b2 c2
            ms' <- zipWithM (\m g -> moment b1 m (Ref g)) ms ds
            vs' <- zipWithM (\v g -> moment b2 v (Ref g * Ref g)) vs ds
            let apply (w,m,v) =
                    let direction = (Ref m / Ref a) / (sqrt (Ref v / Ref b) + Lit eps)
                        base = if wd == 0 then Ref w else Ref w * (1 - Lit lr * Lit wd)
                    in lower (base - Lit lr * direction)
            params <- mapM apply (zip3 ws ms' vs')
            return (params ++ [a,b] ++ ms' ++ vs')
        _ -> failGraph "optimizer: invalid adaptive state"
