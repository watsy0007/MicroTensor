module BenchExpr where
import MicroTensor
import MicroTensor.Autodiff (grad)
import Expr (lower)
import Tensor (runGraph, nodeId)
import System.Environment (getArgs)

repeatExpr :: Int -> (Expr -> Expr) -> Expr -> Expr
repeatExpr 0 _ x = x
repeatExpr n f x = repeatExpr (n-1) f (f x)

build :: String -> Int -> Expr
build mode n = case mode of
    "tree" -> repeatExpr n (\x -> x + x) 1
    "shared-tree" -> repeatExpr n (\x -> share x (\y -> y + y)) 1
    "shared-gradient" -> repeatExpr n (\x -> share x (\y -> y + y)) (grad (\x -> x*x) 2)
    "array" -> let a = vector [1..fromIntegral n] in a + a
    "gradient" -> repeatExpr n (\x -> x + x) (grad (\x -> x*x) 2)
    _ -> error "unknown case"

main :: IO ()
main = do
    args <- getArgs
    case args of
        [mode,size] -> case runGraph (lower (build mode (read size))) of
            Left e -> error e
            Right (out,ns) -> print (nodeId out, length ns)
        _ -> error "expected case and size"
