module TestCPUStack where

import CPU (runCPUMany)
import Tensor (Graph, Tensor, scalar, reshape, neg, input, transpose, add)

-- Keep this independent of expression sharing and AD optimizations.
chain :: Int -> Tensor -> Graph Tensor
chain 0 x = return x
chain n x = neg x >>= chain (n-1)

main :: IO ()
main = do
    result <- runCPUMany $ do
        x <- scalar 7
        y <- chain 6001 x
        view <- reshape [1] y
        return [x,y,view]
    case result of
        Right [[7],[-7],[-7]] -> putStrLn "CPU stack and aliased outputs PASS"
        _ -> error ("unexpected CPU outputs: " ++ show result)

    -- Keep the source, a strided alias, a materialized reshape and repeated
    -- outputs live across a long chain. All reads must precede cleanup.
    outputs <- runCPUMany $ do
        x <- input [2,2] [1,2,3,4]
        t <- transpose x
        flat <- reshape [4] t
        y <- chain 512 x
        z <- add y t
        return [z,flat,t,x,z]
    case outputs of
        Right [[2,5,5,8],[1,3,2,4],[1,3,2,4],[1,2,3,4],[2,5,5,8]] ->
            putStrLn "CPU distant views and repeated outputs PASS"
        _ -> error ("unexpected aliased outputs: " ++ show outputs)
