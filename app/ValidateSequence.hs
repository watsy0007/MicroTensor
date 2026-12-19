{-# LANGUAGE ForeignFunctionInterface #-}
module ValidateSequence where
import GGUF.Forward (forwardSequenceMode, forwardSequenceExperiment, PrecisionPolicy(..))
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped (withMappedModel)
import GGUF.Operations
import Control.Monad (unless, when)
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Foreign.C.Types (CInt)
import Data.List (isSuffixOf)
import Foreign.Storable (peekElemOff)
import System.Environment (getArgs)

foreign import ccall "mt_validate_f32"
    validateF32 :: Ptr Float -> Int64 -> IO CInt

foreign import ccall "mt_validate_write_f32"
    writeF32 :: Ptr Float -> Int64 -> IO CInt

data Output = Full | Quiet | LogitsOnly | Binary deriving (Eq)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,"--probe"] -> experiment path FloatActivation StrictPrecision True
        [path,"--ablate-gate"] -> experiment path Int8Activation LastGateUpFloat False
        [path,"--ablate-down"] -> experiment path Int8Activation LastDownFloat False
        [path,"--ablate-ffn"] -> experiment path Int8Activation LastFFNFloat False
        [path,"--ablate-ffn-output"] -> experiment path Int8Activation LastFFNOutputFloat False
        path:flags -> parse path flags Nothing Nothing Nothing
        _ -> usage
  where
    experiment path mode policy probe = withMappedModel path $ \m -> do
        forwardSequenceExperiment mode policy probe m [0,1,17] emit
        putStrLn "sequence_forward=completed"

usage :: IO a
usage = ioError (userError "usage: validate-sequence MODEL [--int8|--dual-int8|--outlier-int8] [--quiet|--logits-only] [--tokens ID,ID,...]")

parse :: String -> [String] -> Maybe ComputeMode -> Maybe Output -> Maybe [Integer] -> IO ()
parse path flags mode output tokens = case flags of
    [] -> withMappedModel path $ \m -> do
        let ts = maybe [0,1,17] id tokens
            out = maybe Full id output
        when (out == LogitsOnly || out == Binary)
            (putStrLn ("tokens=" ++ show ts))
        forwardSequenceMode (maybe FloatActivation id mode) m ts (emitMode out)
        putStrLn "sequence_forward=completed"
    "--tokens":s:rest -> case (tokens, parseTokens s) of
        (Nothing, Just ts) -> parse path rest mode output (Just ts)
        _ -> usage
    flag:rest -> case (flag, mode, output) of
        ("--int8", Nothing, _) -> parse path rest (Just Int8Activation) output tokens
        ("--dual-int8", Nothing, _) -> parse path rest (Just DualInt8Activation) output tokens
        ("--outlier-int8", Nothing, _) -> parse path rest (Just OutlierInt8Activation) output tokens
        ("--quiet", _, Nothing) -> parse path rest mode (Just Quiet) tokens
        ("--logits-only", _, Nothing) -> parse path rest mode (Just LogitsOnly) tokens
        ("--logits-binary", _, Nothing) -> parse path rest mode (Just Binary) tokens
        _ -> usage

parseTokens :: String -> Maybe [Integer]
parseTokens s = case break (== ',') s of
    (digits, rest) -> if null digits || not (all (\c -> c >= '0' && c <= '9') digits)
        then Nothing
        else let n = read digits :: Integer in case rest of
            [] -> Just [n]
            _:more -> case parseTokens more of
                Nothing -> Nothing
                Just ns -> Just (n:ns)

emit :: String -> Integer -> FloatBuffer -> IO ()
emit = emitMode Full

emitMode :: Output -> String -> Integer -> FloatBuffer -> IO ()
emitMode Quiet _ _ _ = return ()

emitMode Binary name n b = withBufferPtr b $ \p -> do
    unless
        ( n >= 0
        && n <= bufferCapacity b
        && n <= toInteger (maxBound :: Int64)
        )
        (ioError (userError ("invalid buffer: " ++ name)))

    let count = fromInteger n
        logits = "_logits" `isSuffixOf` name

    rc <- if logits
        then writeF32 p count
        else validateF32 p count

    unless (rc == 0)
        (ioError (userError
            ("native validation failed: "
            ++ name ++ " rc=" ++ show rc)))

    when logits
        (putStrLn (name ++ "_binary=" ++ show n))

emitMode out name n b = withBufferPtr b $ \p -> do
    xs <- mapM (peekElemOff p) [0..fromInteger n-1]

    unless
        (all (\x -> not (isNaN x || isInfinite x)) xs)
        (ioError (userError ("nonfinite output: " ++ name)))

    when (out == Full || "_logits" `isSuffixOf` name)
        (putStrLn (name ++ "=" ++ show xs))
