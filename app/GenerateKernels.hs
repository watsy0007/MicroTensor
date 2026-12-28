module GenerateKernels where
import qualified Tensor as T
import qualified Expr as E
import qualified Compiler.Plan as P
import Runtime.Plan
import Compiler.Kernel
import Compiler.StrictCPU (emitStrictCPU)
import Compiler.Metal
import Data.List (nub, intercalate)
import System.Environment (getArgs)

-- External slots: x, y/weight, one, divisor, epsilon.
graph kind width = do
    x <- T.external (if kind == 2 then [2,width] else [2]) 0
    y <- T.external (if kind == 2 then [width] else [2]) 1
    let a = E.Ref x; b = E.Ref y
    z <- case kind of
        0 -> E.lower (a+b)
        1 -> do one <- T.external [] 2; E.lower (a / (E.Ref one + E.exp (-a)) * b)
        _ -> do
            divisor <- T.external [] 3
            eps <- T.external [] 4
            E.lower (b * (a / E.sqrt (E.sum (-1) (a*a) / E.Ref divisor + E.Ref eps)))
    return [z]

entry kind width = do
    plan <- P.compileGenerated (graph kind width)
    let Plan _ tasks env _ _ = plan
    let inputs = [(i,key) | (Plain (T.Node i _ (T.External key)),_) <- tasks]
        compute = [t | (t,_) <- tasks, case t of Plain (T.Node _ _ (T.External _)) -> False; _ -> True]
    case compute of
        [t] -> do
            l <- lowerTask env t
            let Launch _ slots k = l
                keys = map (`lookup` inputs) slots
            if (kind == 2 && not (isRow k)) || any (== Nothing) keys then Left "unexpected fusion/binding" else
                return (kind,width,l,[a | Just a <- keys])
        _ -> Left "expected exactly one generated task"
  where isRow (RowFusion _ _ _ _) = True; isRow _ = False

main = do
    args <- getArgs
    let widths = nub (map read (drop 1 args))
        entries = map (either error id) ([entry 0 0,entry 1 0] ++ [entry 2 w | w <- widths])
        ls = [l | (_,_,l,_) <- entries]
        kernels = nub [k | Launch _ _ k <- ls]
        index (Launch _ _ k) = length (takeWhile (/=k) kernels)
        row (kind,w,l,keys) = "{" ++ intercalate "," (map show [kind,w,index l,length keys]) ++ ",{ " ++ intercalate "," (map show keys) ++ " }}"
    if null widths || any (<=1) widths then error "supply norm widths > 1" else case args of
        "c":_ -> either error putStr (emitStrictCPU entries)
        "header":_ -> putStrLn (unlines ["#pragma once", "static const char *mt_kernel_source = " ++ show (emitMetal ls) ++ ";", "static const struct { int kind,width,id,count,slots[5]; } mt_kernel_entries[] = {", intercalate ",\n" (map row entries), "};"])
        _ -> error "expected c/header WIDTH..."
