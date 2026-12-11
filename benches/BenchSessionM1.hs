module BenchSessionM1 where
import Tensor
import qualified CPU as R
import qualified FastCPU as F
import qualified SessionCPU as S
import Control.Monad (replicateM_)
import System.Environment (getArgs)

graph :: Graph Tensor
graph = do
    a <- input [64,64] (replicate 4096 0.25)
    b <- input [64,64] (replicate 4096 0.5)
    c <- matmul a b
    neg c

main :: IO ()
main = do
    args <- getArgs
    case (F.compile graph,S.compile graph) of
        (Right f,Right s) -> case args of
            ["reference"] -> replicateM_ 10 (R.runCPU graph >>= printHead)
            ["fast"] -> replicateM_ 10 (F.runPlan f >>= forceHead)
            ["session"] -> S.withSession s $ \session -> replicateM_ 10 (S.runSession session [] >>= forceHead)
            _ -> do
                print (F.arenaElements f,S.arenaElements s)
                r <- R.runCPU graph
                a <- F.runPlan f
                S.withSession s $ \session -> do
                    b <- S.runSession session []
                    if r == Right a && a == b then putStrLn "backend match" else error "backend mismatch"
        _ -> error "compile failed"
  where
    forceHead xs = head xs `seq` return ()
    printHead (Left e) = error e
    printHead (Right xs) = forceHead xs

