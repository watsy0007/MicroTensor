module BenchCPUViews where

import CPU (prepareUnary, runUnary)
import Tensor (add, neg)
import Control.Monad (unless)
import Data.List (sort)
import System.CPUTime (getCPUTime)

-- Local uses the previous node. Distant also reads input slot zero.
bench :: Bool -> Int -> IO ()
bench distant n = do
    let chain root = go n root
          where
            go 0 x = return x
            go k x = (if distant then add root x else neg x) >>= go (k-1)
        expected x = if distant then fromIntegral (n+1)*x else x
    program <- either error return (prepareUnary [] chain)
    let trial x = do
            start <- getCPUTime
            result <- runUnary program [x]
            unless (result == Right [expected x]) (error "incorrect rebound result")
            end <- getCPUTime
            return (end-start)
    _ <- trial 1
    times <- mapM trial [2,-1,3,-2,1]
    let ms = fromIntegral (sort times !! 2) / 1e9 :: Double
    putStrLn (unwords [if distant then "distant" else "local",show n,show ms])

main :: IO ()
main = do
    putStrLn "case steps run_ms"
    mapM_ (\n -> bench False n >> bench True n) [128,512,2048]
