module TestCPUSession where
import Tensor
import SessionCPU
import NN
import Control.Monad (unless)

expect :: String -> [Float] -> Graph Tensor -> IO ()
expect name expected g = do
    r <- case compile g of Left e -> return (Left e); Right p -> withSession p $ \session -> fmap Right (runSession session [])
    case r of
        Left e -> error (name ++ ": " ++ e)
        Right xs -> unless (length xs == length expected && and (zipWith (\a b -> abs (a-b) < 0.0001) xs expected)) (error (name ++ ": " ++ show xs))
    putStrLn ("OK " ++ name)
reject :: String -> Graph Tensor -> IO ()
reject name g = case runGraph g of
    Left _ -> putStrLn ("OK reject " ++ name)
    Right _ -> error ("expected rejection: " ++ name)
main :: IO ()
main = do
    expect "scalar" [6] $ do a <- scalar 2; b <- scalar 3; mul a b
    expect "broadcast" [11,22,33,14,25,36] $ do
        a <- input [2,3] [1..6]; b <- input [3] [10,20,30]; add a b
    expect "transpose" [1,4,2,5,3,6] $ input [2,3] [1..6] >>= transpose
    expect "noncontiguous reshape" [1,4,2,5,3,6] $ input [2,3] [1..6] >>= transpose >>= reshape [6]
    expect "expand" [1,2,3,1,2,3] $ input [3] [1..3] >>= expand [2,3]
    expect "sum last" [6,15] $ input [2,3] [1..6] >>= sumAlong (-1)
    expect "sum first" [5,7,9] $ input [2,3] [1..6] >>= sumAlong 0
    expect "max negative" [-2,-1] $ input [2,2] [-3,-2,-1,-4] >>= maxAlong 1
    expect "matmul" [58,64,139,154] $ do
        a <- input [2,3] [1..6]; b <- input [3,2] [7..12]; matmul a b
    expect "matmul view" [14,32,32,77] $ do
        a <- input [2,3] [1..6]; b <- transpose a; matmul a b
    expect "stable softmax" [0.2689414,0.7310586] $ input [2] [1000,1001] >>= softmax 0
    expect "rmsnorm" [1,1] $ do x <- input [2] [2,2]; w <- fill [2] 1; rmsnorm 0 w x
    expect "silu" [0,0.7310586] $ input [2] [0,1] >>= silu
    expect "shared node" [4,16] $ do x <- input [2] [1,2]; y <- add x x; mul y y
    reject "broadcast" $ do a <- fill [2] 0; b <- fill [3] 0; add a b
    reject "axis" $ fill [2] 0 >>= sumAlong 1
    reject "reshape" $ fill [2] 0 >>= reshape [3]
    reject "permutation" $ fill [2,2] 0 >>= permute [0,0]
    reject "zero dimension" $ fill [0] 0
    reject "input length" $ input [2] [1]
    reject "matmul" $ do a <- fill [2,3] 0; b <- fill [2,2] 0; matmul a b
    reject "overflow" $ fill [maxBound :: Int,2] 0
    expect "fused broadcast chain" [22,44,66,28,50,72] $ do
        a <- input [2,3] [1..6]; b <- input [3] [10,20,30]
        c <- add a b; d <- scalar 2; mul c d
    expect "dead node" [3] $ do
        _ <- fill [100] 7; scalar 3
    case compile (do a <- input [4] [1..4]; b <- neg a; c <- neg b; neg c) of
        Left e -> error e
        Right p -> do
            unless (kernelCount p == 1 && arenaElements p == 8) (error "fusion plan")
            (a,b) <- withSession p $ \session -> do x <- runSession session []; y <- runSession session []; return (x,y)
            unless (a == [-1,-2,-3,-4] && a == b) (error "plan replay")
    case compile (input [2,3] [1..6] >>= transpose) of
        Left e -> error e
        Right p -> do
            unless (arenaElements p == 6 && kernelCount p == 0) (error "zero copy")
            withSession p $ \session -> do
                a <- runSession session [(0,[6,5,4,3,2,1])]
                b <- runSession session []
                unless (a == [6,3,5,2,4,1] && b == [1,4,2,5,3,6]) (error "dynamic inputs")
    expect "alias lifetime" [11,15,14,18,17,21] $ do
        a <- input [2,3] [1..6]; b <- transpose a; c <- input [3,2] [10,11,12,13,14,15]; add b c
    putStrLn "M1.2 tests passed"

