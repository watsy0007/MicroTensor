-- | Single-input binding shared by interpreted and generated CPU sessions.
module Runtime.UnaryCPU (Session, withSession, run) where

import Control.Concurrent.MVar (MVar, newMVar, withMVar)
import Runtime.Backend (runChecked)
import qualified StorageCPU as S
import Tensor (Shape, numel)

data Session = Session Int (MVar S.Buffer) S.PersistentSession

-- | Prepare once. The input, workspace and commands live for the callback.
withSession :: (S.Plan -> [(Int,S.Buffer)] -> (S.PersistentSession -> IO a) -> IO a)
            -> Shape -> S.Plan -> (Session -> IO a) -> IO a
withSession prepare dims plan action = S.withBuffer (numel dims) $ \input ->
    prepare plan [(0,input)] $ \session -> do
        lock <- newMVar input
        action (Session (numel dims) lock session)

-- | Serialize rebinding and execution together, including result readback.
run :: Session -> [Float] -> IO (Either String [Float])
run (Session n lock session) xs = runChecked n xs $ S.checkIndices $
    withMVar lock $ \input -> do
        S.writeBuffer input xs
        fmap Right (S.runPersistent session)
