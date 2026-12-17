module ValidateForward where
import GGUF.Forward (forwardSingle)
import GGUF.Mapped (withMappedModel)
import GGUF.Operations
import Control.Monad (unless)
import Foreign.Storable (peekElemOff)
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path $ \m -> forwardSingle m 0 emit
        _ -> ioError (userError "usage: validate-forward MODEL.gguf")
emit :: String -> Integer -> FloatBuffer -> IO ()
emit name n b = withBufferPtr b $ \p -> do
    xs <- mapM (peekElemOff p) [0..fromInteger n-1]
    unless (all (\x -> not (isNaN x || isInfinite x)) xs) (ioError (userError "nonfinite forward output"))
    putStrLn (name ++ "=" ++ show xs)
