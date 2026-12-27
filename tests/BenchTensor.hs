module BenchTensor where
import Tensor
import System.CPUTime (getCPUTime)
import System.Environment (getArgs)
import Control.Monad (unless)

-- A local chain, a distant input on every edge, or two identical edges per step.
work :: String -> Int -> Graph Tensor
work mode n = do
    root <- scalar 1
    let go 0 x = return x
        go k x = do
            y <- case mode of
                "local" -> neg x
                "distant" -> add root x
                "duplicate" -> do a <- neg x; b <- neg x; add a b
                _ -> error "unknown mode"
            go (k-1) y
    go n root

main :: IO ()
main = do
    args <- getArgs
    case args of
        [mode,size] -> do
            let n = read size
            unless (n > 0) (error "expected positive size")
            (out,ns) <- either error return (runGraph (work mode n))
            let count = length ns
            start <- count `seq` getCPUTime
            either error return (validateGraph out ns)
            middle <- getCPUTime
            let (os,cs) = cseGraph [out] ns
                result = nodeId (head os)
                kept = length cs
            end <- result `seq` kept `seq` getCPUTime
            let duplicate = mode == "duplicate"
            unless (count == 1+n*(if duplicate then 3 else 1) &&
                    kept == 1+n*(if duplicate then 2 else 1) && result == kept-1)
                (error "wrong CSE counts")
            either error return (validateGraph (head os) cs)
            print (count,kept,middle-start,end-middle)
        _ -> error "expected MODE SIZE"
