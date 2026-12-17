module ValidateSequence where
import GGUF.Forward (forwardSequenceMode, forwardSequenceExperiment, PrecisionPolicy(..))
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped (withMappedModel)
import GGUF.Operations
import Control.Monad (unless)
import Foreign.Storable (peekElemOff)
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> run path FloatActivation False
        [path,"--quiet"] -> run path FloatActivation True
        [path,"--int8"] -> run path Int8Activation False
        [path,"--int8","--quiet"] -> run path Int8Activation True
        [path,"--dual-int8"] -> run path DualInt8Activation False
        [path,"--dual-int8","--quiet"] -> run path DualInt8Activation True
        [path,"--outlier-int8"] -> run path OutlierInt8Activation False
        [path,"--outlier-int8","--quiet"] -> run path OutlierInt8Activation True
        [path,"--probe"] -> experiment path FloatActivation StrictPrecision True
        [path,"--ablate-gate"] -> experiment path Int8Activation LastGateUpFloat False
        [path,"--ablate-down"] -> experiment path Int8Activation LastDownFloat False
        [path,"--ablate-ffn"] -> experiment path Int8Activation LastFFNFloat False
        [path,"--ablate-ffn-output"] -> experiment path Int8Activation LastFFNOutputFloat False
        _ -> ioError (userError "usage: validate-sequence MODEL [--int8|--dual-int8|--outlier-int8] [--quiet]")
  where
    experiment path mode policy probe = withMappedModel path $ \m -> do
        forwardSequenceExperiment mode policy probe m [0,1,17] emit
        putStrLn "sequence_forward=completed"
    run path mode quiet = withMappedModel path $ \m -> do
        forwardSequenceMode mode m [0,1,17] (if quiet then \_ _ _ -> return () else emit)
        putStrLn "sequence_forward=completed"
emit :: String -> Integer -> FloatBuffer -> IO ()
emit name n b = withBufferPtr b $ \p -> do
    xs <- mapM (peekElemOff p) [0..fromInteger n-1]
    unless (all (\x -> not (isNaN x || isInfinite x)) xs) (ioError (userError "nonfinite output"))
    putStrLn (name ++ "=" ++ show xs)
