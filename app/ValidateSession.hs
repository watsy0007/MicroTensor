module ValidateSession where
import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped (withMappedModel)
import ValidateSequence (emitMode, Output(LogitsOnly), parseTokens)
import Control.Monad (forM_, unless)
import Control.Exception (try, IOException)
import System.Environment (getArgs)

check :: Bool -> IO ()
check b = unless b (ioError (userError "session assertion failed"))
reject :: IO () -> IO ()
reject action = do
    r <- try action :: IO (Either IOException ())
    case r of Left _ -> return (); Right _ -> check False

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,mode,cap,ids] -> case parseTokens ids of
            Just ts -> withMappedModel path $ \m -> do
                let cm = if mode == "dual" then DualInt8Activation else FloatActivation
                check (mode == "dual" || mode == "float")
                escaped <- withDecoderSession cm m (read cap) (emitMode LogitsOnly) $ \s -> do
                    check (decoderCapacity s == read cap)
                    reject (decodeToken s (-1))
                    p <- decoderPosition s
                    check (p == 0)
                    forM_ (zip [1..] ts) $ \(i,t) -> do
                        decodeToken s t
                        n <- decoderPosition s
                        check (n == i)
                    if toInteger (length ts) == decoderCapacity s then reject (decodeToken s 0) else return ()
                    resetDecoder s
                    n <- decoderPosition s
                    check (n == 0)
                    forM_ ts (decodeToken s)
                    return s
                reject (decodeToken escaped 0)
                reject (resetDecoder escaped)
                putStrLn "session=completed"
            Nothing -> check False
        _ -> check False
