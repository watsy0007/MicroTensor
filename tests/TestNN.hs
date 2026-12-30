module TestNN where
import Tensor hiding (embedding)
import NN
import qualified CPU as C
import qualified StorageCPU as S
import Control.Monad (unless)

expect :: String -> Shape -> [Float] -> Graph Tensor -> IO ()
expect name dims expected g = do
    case runGraph g of
        Left e -> error e
        Right (t,_) -> unless (shape t == dims) (error (name ++ ": shape"))
    r <- C.runCPU g
    case r of
        Left e -> error e
        Right xs -> verify "CPU" xs
    case S.compile g of
        Left e -> error e
        Right p -> S.withSession p $ \s -> S.runSession s >>= verify "StorageCPU"
    putStrLn ("OK " ++ name)
  where
    verify backend xs = unless (length xs == length expected && and (zipWith close xs expected)) (error (name ++ " " ++ backend ++ ": " ++ show xs))
    close a b = abs (a-b) <= 0.0001 + 0.0001 * abs b

reject :: String -> Graph Tensor -> IO ()
reject name g = case runGraph g of
    Left _ -> putStrLn ("OK reject " ++ name)
    Right _ -> error ("expected rejection: " ++ name)

main :: IO ()
main = do
    expect "linear vector" [2] [14,32] $ do
        w <- input [2,3] [1..6]; x <- input [3] [1,2,3]; linear w x
    expect "linear rank3" [2,1,2] [14,32,32,77] $ do
        w <- input [2,3] [1..6]; x <- input [2,1,3] [1..6]; linear w x
    expect "embedding repeated" [3,2] [5,6,1,2,5,6] $ do
        w <- input [3,2] [1..6]; embedding w [2,0,2]
    expect "softmax rows" [2,2] [0.26894142,0.73105858,0.5,0.5] $ do
        x <- input [2,2] [1000,1001,-1000,-1000]; softmax (-1) x
    expect "rmsnorm rows" [2,2] [0.84852814,2.2627417,1,2] $ do
        x <- input [2,2] [3,4,2,2]; w <- input [2] [1,2]; rmsnorm 0 w x
    expect "rmsnorm zero" [2] [0,0] $ do
        x <- fill [2] 0; w <- fill [2] 1; rmsnorm 0.00001 w x
    expect "silu" [3] [-0.26894142,0,0.73105858] $ input [3] [-1,0,1] >>= silu
    expect "swiglu" [2] [0.73105858,3.52318831] $ do
        w <- input [2,2] [1,0,0,1]; x <- input [2] [1,2]; swiglu w w w x
    reject "linear mismatch" $ do w <- fill [2,3] 0; x <- fill [2] 0; linear w x
    reject "linear scalar" $ do w <- fill [2,3] 0; x <- scalar 0; linear w x
    reject "embedding negative" $ fill [3,2] 0 >>= \w -> embedding w [-1]
    reject "embedding upper bound" $ fill [3,2] 0 >>= \w -> embedding w [3]
    reject "embedding empty" $ fill [3,2] 0 >>= \w -> embedding w []
    reject "swiglu mismatch" $ do w <- fill [2,2] 0; v <- fill [3,2] 0; x <- fill [2] 0; swiglu w w v x
    putStrLn "M2.1 tests passed"
