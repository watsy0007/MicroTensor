-- Compile the examples using only the public interface.
module TestPublicMath (run) where
import Prelude hiding (exp, log, sqrt, sum, maximum)
import MicroTensor

silu :: Expr -> Expr
silu x = x / (1 + exp (-x))

softmax :: Expr -> Expr
softmax x =
    let e = exp (x - maximum (-1) x)
    in e / sum (-1) e

rmsnorm :: Expr -> Expr -> Expr
rmsnorm w x = w * (x / sqrt (mean (-1) (x * x) + 1e-6))

expect :: String -> [Float] -> Expr -> IO ()
expect name expected expr = do
    actual <- eval expr
    case actual of
        Right xs | length xs == length expected && and (zipWith close xs expected) ->
            putStrLn (name ++ " PASS")
        _ -> error (name ++ " expected " ++ show expected ++ " got " ++ show actual)
  where
    close a b = abs (a - b) <= 1e-5 * (1 + abs b)

reject :: String -> Expr -> IO ()
reject name expr = do
    result <- eval expr
    case result of
        Left _ -> putStrLn (name ++ " PASS")
        Right xs -> error (name ++ " unexpectedly returned " ++ show xs)

run :: IO ()
run = do
    let a = matrix [[1,2,3],[4,5,6]]
    expect "public silu" [0,0.7310586] (silu (vector [0,1]))
    expect "public softmax" [0.26894142,0.73105858,0.5,0.5]
        (softmax (matrix [[1000,1001],[-500,-500]]))
    expect "public rmsnorm" [0.84852814,2.2627417] (rmsnorm (vector [1,2]) (vector [3,4]))
    expect "public log" [-1,0,2] (log (exp (vector [-1,0,2])))
    expect "public keep axis" [-1,0,1,-1,0,1] (a - mean (-1) a)
    expect "public total sharing" [24.5] (sumAll a + meanAll a)
    expect "public scalar mean" [7] (meanAll (scalar 7))
    expect "public transpose mean" [3.5] (meanAll (transpose a))
    expect "public matmul" [14,32,32,77] (matmul a (transpose a))
    expect "public permute" [1,4,2,5,3,6] (reshape [6] (permute [1,0] a))
    expect "public expand" [2,4,6] (sum 0 (expand [2,3] (vector [1,2,3])))
    reject "public bad axis" (mean 2 a)
    reject "public unsupported abs" (abs a)
    reject "public unsupported signum" (signum a)
