module TestCPUStack where

import CPU (runCPUMany)
import Tensor (Graph, Tensor, scalar, reshape, neg)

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
