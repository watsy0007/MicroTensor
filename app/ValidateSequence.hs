module ValidateSequence where
import GGUF.Forward (forwardSequence)
import GGUF.Mapped (withMappedModel)
import GGUF.Operations
import Control.Monad (unless)
import Foreign.Storable (peekElemOff)
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path $ \m -> forwardSequence m [0,1,17] emit
        [path,"--quiet"] -> withMappedModel path $ \m -> do
            forwardSequence m [0,1,17] (\_ _ _ -> return ())
            putStrLn "quiet_forward=completed"
        _ -> ioError (userError "usage: validate-sequence MODEL [--quiet]")
emit :: String -> Integer -> FloatBuffer -> IO ()
emit name n b = withBufferPtr b $ \p -> do
    xs <- mapM (peekElemOff p) [0..fromInteger n-1]
    unless (all (\x -> not (isNaN x || isInfinite x)) xs) (ioError (userError "nonfinite output"))
    putStrLn (name ++ "=" ++ show xs)
