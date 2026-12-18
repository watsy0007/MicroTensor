module ValidatePrefill where
import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped (withMappedModel)
import ValidateSequence (emitMode, Output(LogitsOnly), parseTokens)
import Control.Monad (unless)
import Control.Exception (try, IOException)
import System.Environment (getArgs)

check :: Bool -> IO ()
check b = unless b (ioError (userError "prefill assertion failed"))
reject :: IO () -> IO ()
reject action = do
    r <- try action :: IO (Either IOException ())
    case r of Left _ -> return (); Right _ -> check False

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,mode,capacity,ids] -> case parseTokens ids of
            Just ts -> withMappedModel path $ \m -> do
                check (mode == "float" || mode == "dual")
                let cm = if mode == "dual" then DualInt8Activation else FloatActivation
                    cap = read capacity
                    short = [42,17,0]
                    n = toInteger (length ts)
                escaped <- withDecoderSession cm m cap (emitMode LogitsOnly) $ \s -> do
                    let at p = decoderPosition s >>= \q -> check (p == q)
                    prefill s []
                    at 0
                    reject (prefill s [0,-1,17])
                    reject (prefill s (replicate (fromInteger cap + 1) 0))
                    at 0
                    prefill s (take 2 ts)
                    at 2
                    reject (prefill s [0,-1])
                    reject (prefill s (replicate (fromInteger cap - 1) 0))
                    at 2
                    prefill s (take (length ts - 3) (drop 2 ts))
                    decodeToken s (last ts)
                    at n
                    resetDecoder s
                    prefill s short
                    at 3
                    resetDecoder s
                    prefill s ts
                    at n
                    if n == cap then reject (prefill s [0]) else return ()
                    at n
                    return s
                reject (prefill escaped [])
                reject (prefill escaped [0])
                putStrLn "prefill=completed"
            Nothing -> check False
        _ -> check False
