module BenchStorageM1 where
import Tensor
import StorageCPU
import Control.Monad (replicateM_)
import System.CPUTime (getCPUTime)
measure name f = do
    a <- getCPUTime
    x <- f
    b <- getCPUTime
    putStrLn (name ++ " CPU ps: " ++ show (b-a))
    return x
main = do
    p <- measure "plan (forced arena size)" $ case compileWith [0] graph of
        Left e -> error e
        Right p -> arenaElements p `seq` return p
    a <- getCPUTime
    withSession p $ \s -> do
        b <- getCPUTime
        putStrLn ("session init CPU ps: " ++ show (b-a))
        withBuffer 256 $ \buf -> do
            writeBuffer buf (replicate 256 1)
            _ <- measure "100 uploads" (replicateM_ 100 (updateSlot s 0 0 256 buf))
            _ <- measure "100 runs" (replicateM_ 100 (runInto s buf))
            return ()
  where graph = do
            x <- input [1,256] (replicate 256 1)
            w <- input [256,256] (replicate 65536 0.01)
            transpose w >>= matmul x

