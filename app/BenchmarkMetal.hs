module BenchmarkMetal where
import Backend.TransformerMetal
import Runtime.Benchmark
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path, "metal", context, count, trials] ->
            run path (\m cap -> withMetalSession m cap (\_ _ -> return ())) (read context) (read count) (read trials)
        _ -> ioError (userError "expected MODEL metal CONTEXT DECODE TRIALS")
