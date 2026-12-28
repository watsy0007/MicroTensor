module CompilerCases where
import qualified Tensor as T
import qualified Expr as E
import qualified Compiler.Plan as P
import Runtime.Plan
import qualified Compiler.AOT as A
import CasesFFN (ffnCases)

cases :: [(String,T.Graph [T.Tensor],Bool)]
cases = [("rms-" ++ show r ++ "-" ++ show d, rms r d,True) | r <- [1,8,32,128], d <- [1,31,32,33,128,512,1024,4096]] ++
    [("sum", reduction False,False),("shared",reduction True,False),("transpose", transposed,False)] ++
    [(name,g,True) | (name,g,_) <- ffnCases]
  where
    rms r d = do
        x <- T.input [r,d] [fromIntegral (i `mod` 101-50)/32 | i <- [0..r*d-1]]
        w <- T.input [d] (replicate d 0.75)
        let a = E.Ref x
        y <- E.lower (E.Ref w * (a / E.sqrt (E.mean (-1) (a*a) + 0.00001)))
        return [y]
    reduction shared = do
        x <- T.input [8,33] (replicate 264 0.25)
        p <- T.mul x x
        s <- T.sumAlong 1 p
        if shared then do y <- T.add x s; return [s,y,p] else return [s]
    transposed = do
        x <- T.input [33,8] [fromIntegral (i `mod` 17) | i <- [0..263]]
        t <- T.transpose x
        y <- T.maxAlong 1 t
        return [y]

plans = [(name, either error id (P.compileMany g), either error id (P.compileGenerated g), row) | (name,g,row) <- cases]
launches = concat [either error id (A.lowerPlan p) | (_,_,p,_) <- plans]
