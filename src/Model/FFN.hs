module Model.FFN (ffn) where

import Tensor
import NN (rmsnorm, swiglu)

-- Weights use the checkpoint convention [out,in].
-- Input is [rows,dim]; the residual must have exactly the same shape.
ffn :: Float -> Tensor -> Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
ffn eps norm gate up down x = do
    check (eps > 0 && eps <= 3.402823466e38) "ffn: invalid epsilon"
    case shape x of
        [_,d] -> check (shape norm == [d]) "ffn: norm shape mismatch"
        _ -> failGraph "ffn: expected rank-2 input"
    z <- rmsnorm eps norm x
    y <- swiglu gate down up z
    check (shape y == shape x) "ffn: residual shape mismatch"
    add x y
