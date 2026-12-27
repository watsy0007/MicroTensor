-- | Execute AOT programs linked with their generated C table.
module MicroTensor.Compile.GeneratedCPU (Session, linked, withSession, run) where

import Compiler.AOT (Program(..), launches)
import qualified Compiler.GeneratedCPU as G
import Runtime.UnaryCPU (Session, run)
import qualified Runtime.UnaryCPU as U
import qualified StorageCPU as S

-- | Check the linked table before opening a session.
linked :: Program -> IO Bool
linked = G.linked . launches

withSession :: Program -> (Session -> IO a) -> IO a
withSession (Program dims _ plan _) =
    U.withSession (S.withGeneratedBindings G.prepare) dims plan
