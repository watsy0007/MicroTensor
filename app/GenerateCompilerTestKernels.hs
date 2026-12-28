module GenerateCompilerTestKernels where
import CompilerCases
import MetalCases (manifest)
import qualified AOTCases as E
import qualified MicroTensor.Compile.AOT as A
import Compiler.C
import Compiler.Metal
import System.Environment (getArgs)
main = do
    args <- getArgs
    putStr (case args of
        ["expr-c"] -> A.emitC E.programs
        ["expr-metal"] -> A.emitMetal E.programs
        ["expr-manifest"] -> manifest E.programs
        ["metal"] -> emitMetal launches
        _ -> emitC launches)
