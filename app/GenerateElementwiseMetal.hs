module GenerateElementwiseMetal where
import ElementwiseCases
import Compiler.Kernel
import Compiler.Metal
import Runtime.Plan
import Data.List (nub)
main :: IO ()
main = putStr (emitMetal (nub [either error id (lowerTask env t) | (_,Plan _ ts env _ _) <- plans, (t@(Fused _ _ _),_) <- ts]))
