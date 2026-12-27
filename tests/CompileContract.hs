-- Exercise only the public expression and compiler APIs.
module CompileContract (shapes, oversized) where

import MicroTensor
import MicroTensor.Autodiff (grad)
import Control.Monad (unless)

shapes :: String -> (Shape -> (Expr -> Expr) -> Either String p)
       -> (p -> Shape) -> (p -> Shape) -> IO ()
shapes name compile inputShape outputShape = do
    let check dims f out = case compile dims f of
            Left e -> error e
            Right p -> unless (inputShape p == dims && outputShape p == out)
                (error (name ++ " shape mismatch"))
        loss x = meanAll (x*x)
    check [] id []
    check [1] id [1]
    check [2,3] transpose [3,2]
    check [2,3] loss []
    check [2,3] (grad loss) [2,3]
    check [2,3] (const (vector [1,2])) [2]
    putStrLn (name ++ " program shapes PASS")

-- An oversize binding must fail before forcing its elements or remaining tail.
oversized :: ([Float] -> IO (Either String [Float])) -> IO ()
oversized run = do
    result <- run (replicate 4 (error "forced invalid input") ++ error "forced input tail")
    unless (result == Left "compiled input size mismatch") (error "expected size mismatch")
