module ValidateC31 where

import MicroTensor
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile as C
import ValidateM10 (stack, dims, samples, trial)
import Expr (lower)
import Tensor (runGraph, shape, Node(..), Op(..))
import System.Environment (getArgs)
import System.CPUTime (getCPUTime)
import Control.Monad (unless)

-- Hold layer boundaries fixed. Only the final fan-out changes.
model :: String -> String -> Int -> Expr -> Expr
model mode pass n =
    let f = stack True n
        square y = meanAll (y*y)
        loss x = let y = f x in if mode == "plain" then square y else share y square
    in case pass of
        "forward" -> f
        "loss" -> loss
        "grad" -> grad loss
        _ -> error "invalid pass"

-- Equal primal values do not imply equal derivatives or binding scopes.
guards :: IO ()
guards = do
    let check name expected e = do
            result <- eval e
            unless (result == Right [expected]) (error (name ++ ": " ++ show result))
        square x = share x (\y -> y*y)
        different x = square x - share x (\y -> 3*y)
        captured x = share x (\a -> grad (\b -> a*b) a)
        zero z = share (scalar z) (\v -> 1/v)
    check "equal primals" 3 (grad different 3)
    check "independent constant" 3 (grad (\x -> square x - x*3) 3)
    check "nested binding" 1 (grad captured 3)
    check "second derivative" 2 (grad (grad square) 3)
    check "signed zeros" (1/0) (zero 0 - zero (negate 0))
    result <- eval (share (scalar (0/0)) (\x -> x-x))
    case result of
        Right [x] | x /= x -> putStrLn "C3.1 sharing guards: 6 PASS"
        _ -> error "NaN propagation"

main :: IO ()
main = do
    args <- getArgs
    case args of
        ["guards"] -> guards
        [mode,pass,size] -> do
            let n = read size
                f = model mode pass n
                x = tensor dims (head samples)
            unless (mode `elem` ["plain","share"] && n > 0 && n <= 32)
                (error "invalid case")
            start <- getCPUTime
            case runGraph (lower (f x)) of
                Left msg -> error msg
                Right (out,ns) -> do
                    let nodes = length ns
                        products = length [() | Node _ _ (MatMul _ _) <- ns]
                    end <- nodes `seq` getCPUTime
                    unless (shape out == (if pass == "loss" then [] else dims))
                        (error "wrong result shape")
                    print (nodes,products,end-start)
            case C.compile dims f of
                Left msg -> error msg
                Right program -> mapM_ (trial f program) (take 6 (cycle samples))
        _ -> error "expected MODE PASS DEPTH"
