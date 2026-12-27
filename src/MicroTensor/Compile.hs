-- | Reusable, single-input reference CPU graphs. No native code generation.
module MicroTensor.Compile (Program, compile, compileArena, arenaElements, run) where

import CPU (Program, prepareUnary, prepareArena, arenaElements, runUnary)
import Tensor (Shape)
import Expr (Expr(Ref), lower)

-- | Lower and validate once for a fixed shape. Retain the result for reuse.
compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = prepareUnary dims (lower . f . Ref)

-- | Opt in to static offsets and one private FP32 arena per execution.
compileArena :: Shape -> (Expr -> Expr) -> Either String Program
compileArena dims f = prepareArena dims (lower . f . Ref)

-- | Bind a fresh flat row-major input and return the flat result.
run :: Program -> [Float] -> IO (Either String [Float])
run = runUnary
