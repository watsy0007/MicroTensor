module TestSymbolicFormulas where
import Tensor
import Expr (Expr(..), lower)
import qualified NN
import TestNN (expect, reject)
import Control.Monad (unless)

main :: IO ()
main = do
    expect "formula arithmetic" [2,3] [22,44,66,28,50,72] $ do
        a <- input [2,3] [1..6]
        b <- input [3] [10,20,30]
        lower ((Ref a + Ref b) * 2)
    expect "formula swiglu" [2] [0.73105858,3.52318831] $ do
        x <- input [2] [1,2]
        lower (NN.swigluE (Ref x) (Ref x))
    expect "formula softmax stable" [2] [0.26894142,0.73105858] $ do
        x <- input [2] [1000,1001]
        lower (NN.softmaxE 0 (Ref x))
    expect "formula rmsnorm" [2] [0.84852814,2.2627417] $ do
        x <- input [2] [3,4]
        w <- input [2] [1,2]
        lower (NN.rmsnormE 0 (Ref w) (Ref x))
    reject "formula invalid axis" $ do
        x <- fill [2] 1
        lower (NN.softmaxE 1 (Ref x))
    reject "formula invalid broadcast" $ do
        a <- fill [2] 1
        b <- fill [3] 1
        lower (Ref a + Ref b)
    case runGraph (input [2] [1,2] >>= NN.softmax 0) of
        Left e -> error e
        Right (_,ns) -> unless (length [() | Node _ _ (Unary Exp _) <- ns] == 1)
            (error "softmax must share exponential")
    putStrLn "M6.0 FORMULA: PASS"
