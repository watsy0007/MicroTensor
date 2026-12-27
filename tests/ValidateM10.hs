module ValidateM10 where

import MicroTensor
import MicroTensor.NN (sequential)
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile as C
import TestPublicMath (ffn)
import Expr (lower)
import Tensor (runGraph, shape, Node(..), Op(..))
import System.Environment (getArgs)
import System.CPUTime (getCPUTime)
import Control.Monad (unless)

block :: Expr -> Expr
block = ffn (vector [1,0.75])
    (matrix [[0.5,-0.25],[0.2,0.1],[-0.3,0.4]])
    (matrix [[0.1,0.3],[-0.4,0.2],[0.5,0.6]])
    (matrix [[0.3,0.2,-0.1],[0.2,-0.5,0.4]])

stack :: Bool -> Int -> Expr -> Expr
stack True n = sequential (replicate n block)
stack False n = foldr (.) id (replicate n block)

model :: Bool -> Bool -> Int -> Expr -> Expr
model shared backward n =
    let f = stack shared n
        loss x = let y = f x in share y (\z -> meanAll (z*z))
    in if backward then grad loss else f

dims :: Shape
dims = [2,2]

samples :: [[Float]]
samples = [[0.4,-0.7,0.5,0.2],[-0.6,0.25,0.1,-0.8]]

-- CPU picoseconds, excluding formatting. Force the result before stopping.
timed :: IO (Either String [Float]) -> IO (Integer,[Float])
timed action = do
    start <- getCPUTime
    r <- action
    case r of
        Left msg -> error msg
        Right ys -> do
            let checksum = Prelude.sum ys
            end <- checksum `seq` getCPUTime
            return (end-start,ys)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [mode,dir,size] -> do
            let n = read size
                backward = dir == "grad"
                f = model (mode == "shared") backward n
            unless (mode `elem` ["raw","shared"] && dir `elem` ["grad","forward"]
                    && n > 0 && n <= (if mode == "raw" then 4 else 8)) (error "invalid case")
            start <- getCPUTime
            case runGraph (lower (f (tensor dims (head samples)))) of
                Left msg -> error msg
                Right (out,ns) -> do
                    let nodes = length ns
                    end <- nodes `seq` getCPUTime
                    unless (shape out == dims) (error "wrong result shape")
                    unless (backward || length [() | Node _ _ (MatMul _ _) <- ns] == 3*n)
                        (error "projection count")
                    print (nodes,end-start)
            case C.compile dims f of
                Left msg -> error msg
                Right program -> mapM_ (trial f program) (take 6 (cycle samples))
        _ -> error "expected MODE DIRECTION DEPTH"

trial f program xs = do
    direct <- timed (eval (f (tensor dims xs)))
    reused <- timed (C.run program xs)
    unless (snd direct == snd reused) (error "compiled result mismatch")
    print (direct,reused)
