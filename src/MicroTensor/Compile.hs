-- | Reusable, single-input reference CPU graphs. No native code generation.
module MicroTensor.Compile (Program, compile, run) where

import CPU (Program, prepareUnary, runUnary)
import Tensor (Shape)
import Expr (Expr(Ref), lower)

-- | Lower and validate once for a fixed shape. Retain the result for reuse.
compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = prepareUnary dims (lower . f . Ref)

-- | Bind a fresh flat row-major input and return the flat result.
run :: Program -> [Float] -> IO (Either String [Float])
run = runUnary
