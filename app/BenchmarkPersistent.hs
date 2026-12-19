module BenchmarkPersistent where
import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import Runtime.Benchmark
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs

    case args of
        [path, mode, context, decode, trials] -> do
            check "invalid mode"
                (mode == "float" || mode == "dual")

            let cm = if mode == "dual"
                     then DualInt8Activation
                     else FloatActivation

            run path (\m cap -> withDecoderSession cm m cap (\_ _ _ -> return ()))
                (read context)
                (read decode)
                (read trials)

        _ -> ioError (userError
            "expected MODEL MODE CONTEXT DECODE TRIALS")

