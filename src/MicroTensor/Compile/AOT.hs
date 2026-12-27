-- | Export the generated kernels of one or more programs as a single table.
-- Plain tasks, including MatMul, remain in the host execution plan.
module MicroTensor.Compile.AOT
    (Program, compile, inputShape, outputShape, launchCount, emitC, emitMetal) where

import Compiler.AOT (Program, compile, inputShape, outputShape, launches)
import qualified Compiler.C as C
import qualified Compiler.Metal as Metal

-- | Number of generated dispatches before deduplication.
launchCount :: Program -> Int
launchCount = length . launches

emitC, emitMetal :: [Program] -> String
emitC = C.emitC . concatMap launches
emitMetal = Metal.emitMetal . concatMap launches
