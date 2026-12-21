module GenerateRowFusionKernels where
import Compiler.Kernel
import Compiler.C
import Compiler.Metal
import qualified Runtime.Plan as P
import qualified Tensor as T
import System.Environment (getArgs)
main = do
    args <- getArgs
    let ds = [1,31,32,33,128,512,1024,4096,4097,16384]
        ls = map make ds
    putStr (if args == ["metal"] then emitMetal ls else emitC ls)
  where
    make d = either error id (lowerRowFusion ReduceSum 8 d env (P.B T.Mul x x) 4 ep)
      where
        env = [(0,P.View 0 0 [8,d] [d,1]),(1,P.View 1 0 [d] [1]),(2,P.View 2 0 [1] [0]),(3,P.View 3 0 [1] [0])]
        x = P.Load 0
        ep = P.B T.Mul (P.Load 1) (P.B T.Div x (P.U T.Sqrt (P.B T.Add (P.B T.Div (P.Load 4) (P.Load 2)) (P.Load 3))))
