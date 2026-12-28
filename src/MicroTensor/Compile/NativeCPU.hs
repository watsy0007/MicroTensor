-- | Fixed-shape Expr programs backed by StorageCPU and the native C kernels.
-- Keep the FFI dependency out of the reference-only MicroTensor.Compile.
module MicroTensor.Compile.NativeCPU (Program, Session, compile, inputShape, outputShape, withSession, run) where

import Runtime.UnaryCPU (Session, run)
import qualified Runtime.UnaryCPU as U
import Expr (Expr, lowerUnary)
import qualified StorageCPU as S
import Runtime.Plan (forcePlan, outputShapes)
import qualified Compiler.Plan as P
import Tensor (Shape, external)

data Program = Program Shape Shape S.Plan

inputShape, outputShape :: Program -> Shape
inputShape (Program s _ _) = s
outputShape (Program _ s _) = s

-- The external key belongs to this program. Captured literals stay immutable.
compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = do
    plan <- P.compile (external dims 0 >>= lowerUnary f)
    case outputShapes plan of
        [out] -> forcePlan plan `seq` return (Program dims out plan)
        _ -> Left "expected one native output"

withSession :: Program -> (Session -> IO a) -> IO a
withSession (Program dims _ plan) = U.withSession S.withPersistentBindings dims plan
