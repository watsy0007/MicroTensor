module Model.FFN (ffn) where

import Tensor
import NN (rmsnorm, linear, swigluE)
import Expr (Expr(Ref), lower)
import Model.FFNExpression

-- Weights use the checkpoint convention [out,in].
-- Input is [rows,dim]; the residual must have exactly the same shape.
ffn :: Float -> Tensor -> Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
ffn eps norm gate up down x = do
    check (eps > 0 && eps <= 3.402823466e38) "ffn: invalid epsilon"
    case shape x of
        [_,d] -> check (shape norm == [d]) "ffn: norm shape mismatch"
        _ -> failGraph "ffn: expected rank-2 input"
    check (shape gate == shape up) "ffn: gate/up mismatch"
    case (shape gate, shape down) of
        ([h,d], [o,k]) -> check (h == k && d == o) "ffn: down mismatch"
        _ -> failGraph "ffn: expected rank-2 weights"
    expressFFN ops norm gate up down x
  where
    ops = FFNOps (rmsnorm eps)
        (\g u z -> do a <- linear g z; b <- linear u z; return (a,b))
        (\g u -> lower (swigluE (Ref g) (Ref u)))
        linear
        (\a b -> do
            check (shape a == shape b) "ffn: residual shape mismatch"
            add a b)
