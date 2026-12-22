module BenchGraph where
import Tensor
import System.Environment (getArgs)

chain :: Int -> Int -> Tensor -> [Tensor] -> Graph [Tensor]
chain 0 _ x acc = return (x:acc)
chain n stride x acc = do
    y <- neg x
    chain (n-1) stride y (if n `mod` stride == 0 then x:acc else acc)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [size,step] -> do
            let n = read size
                stride = read step
            if n <= 0 || stride <= 0 then error "positive arguments required"
            else case runStorageGraphMany (scalar 1 >>= \x -> chain n stride x []) of
                Right (ts,ns) | length ns == n+1 && length ts == 1+n `div` stride
                    && nodeId (head ts) == n -> print (sum (map nodeId ts))
                _ -> error "graph benchmark verification failed"
        _ -> error "expected SIZE STRIDE"
