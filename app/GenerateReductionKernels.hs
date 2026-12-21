module GenerateReductionKernels where
import Compiler.Kernel
import Compiler.C
import Compiler.Metal
import qualified Runtime.Plan as P
import qualified Tensor as T
import Data.List (nub)
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    let ds = [1,7,31,32,33,128,512,1024,4096,4097,16384]
        launches = [make d mode | d <- ds, mode <- [0..4::Int]]
    let keys = nub [k | Launch _ _ k <- launches]
        ids = [length (takeWhile (/= k) keys) | Launch _ _ k <- launches]
    putStr (if args == ["ids"] then unlines ["static const unsigned kernel_ids[] = {" ++ concatMap (\i -> show i ++ ",") ids ++ "};"] else if args == ["metal"] then emitMetal launches else emitC launches)
  where
    make d mode = either error id (lowerReduction op 8 d env expr)
      where
        op = if mode == 1 then ReduceMax else ReduceSum
        view = if mode == 3 then P.View 0 0 [8,d] [1,8] else P.View 0 0 [8,d] [d,1]
        env = [(0,view),(1,P.View 1 0 [d] [1])]
        x = P.Load 0
        expr = if mode == 2 then P.B T.Mul x x else if mode == 4 then P.B T.Add x (P.Load 1) else x
