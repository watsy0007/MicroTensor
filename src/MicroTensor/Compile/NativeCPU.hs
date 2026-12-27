-- | Fixed-shape Expr programs backed by StorageCPU and the native C kernels.
-- Keep the FFI dependency out of the reference-only MicroTensor.Compile.
module MicroTensor.Compile.NativeCPU (Program, Session, compile, withSession, run) where

import Control.Concurrent.MVar (MVar, newMVar, withMVar)
import Expr (Expr(Ref), lower)
import qualified StorageCPU as S
import Tensor (Shape, external, numel)

data Program = Program Int S.Plan
data Session = Session Int (MVar S.Buffer) S.PersistentSession

-- The external key belongs to this program. Captured literals stay immutable.
compile :: Shape -> (Expr -> Expr) -> Either String Program
compile dims f = do
    plan <- S.compile (external dims 0 >>= lower . f . Ref)
    S.forcePlan plan `seq` return (Program (numel dims) plan)

-- | Prepare once. The input, workspace and commands live for the callback.
withSession :: Program -> (Session -> IO a) -> IO a
withSession (Program n plan) action = S.withBuffer n $ \input ->
    S.withPersistentBindings plan [(0,input)] $ \session -> do
        lock <- newMVar input
        action (Session n lock session)

-- | Serialize rebinding and execution together, including result readback.
run :: Session -> [Float] -> IO (Either String [Float])
run (Session n lock session) xs
    | length xs /= n = return (Left "compiled input size mismatch")
    | otherwise = withMVar lock $ \input -> do
        S.writeBuffer input xs
        fmap Right (S.runPersistent session)
