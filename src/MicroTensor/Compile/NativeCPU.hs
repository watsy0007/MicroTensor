-- | Fixed-shape Expr programs backed by StorageCPU and the native C kernels.
-- Keep the FFI dependency out of the reference-only MicroTensor.Compile.
module MicroTensor.Compile.NativeCPU (Program, Session, compile, inputShape, outputShape, withSession, run) where

import Control.Concurrent.MVar (MVar, newMVar, withMVar)
import Expr (Expr, lowerUnary)
import Runtime.Backend (runChecked)
import qualified StorageCPU as S
import Tensor (Shape, external, numel)

data Program = Program Shape Shape S.Plan
data Session = Session Int (MVar S.Buffer) S.PersistentSession

inputShape, outputShape :: Program -> Shape
inputShape (Program s _ _) = s
outputShape (Program _ s _) = s

-- The external key belongs to this program. Captured literals stay immutable.
compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = do
    plan <- S.compile (external dims 0 >>= lowerUnary f)
    case S.outputShapes plan of
        [out] -> S.forcePlan plan `seq` return (Program dims out plan)
        _ -> Left "expected one native output"

-- | Prepare once. The input, workspace and commands live for the callback.
withSession :: Program -> (Session -> IO a) -> IO a
withSession (Program dims _ plan) action = S.withBuffer (numel dims) $ \input ->
    S.withPersistentBindings plan [(0,input)] $ \session -> do
        lock <- newMVar input
        action (Session (numel dims) lock session)

-- | Serialize rebinding and execution together, including result readback.
run :: Session -> [Float] -> IO (Either String [Float])
run (Session n lock session) xs = runChecked n xs $
    withMVar lock $ \input -> do
        S.writeBuffer input xs
        fmap Right (S.runPersistent session)
