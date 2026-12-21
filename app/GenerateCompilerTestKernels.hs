module GenerateCompilerTestKernels where
import CompilerCases
import Compiler.C
import Compiler.Metal
import System.Environment (getArgs)
main = do
    args <- getArgs
    putStr (if args == ["metal"] then emitMetal launches else emitC launches)
