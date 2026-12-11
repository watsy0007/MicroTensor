module Main where
import Tensor
import NN
import CPU
main :: IO ()
main = do
    v <- runCPU $ do
        x <- input [2,3] [1..6]
        w <- input [3,2] [7..12]

        y <- matmul x w

        softmax (-1) y
    case v of
        Left e -> error e
        Right xs -> print xs
