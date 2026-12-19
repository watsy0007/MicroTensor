{-# LANGUAGE ForeignFunctionInterface #-}
module GenerateGGUF where

import GGUF.Architecture (readSpec, context, vocabulary)
import GGUF.Backend (ComputeMode(..))
import GGUF.Forward
import GGUF.Mapped
import GGUF.Metadata (MetadataEntry(..), MetadataValue(..))
import GGUF.Model (lookupMetadata)
import GGUF.Operations
import qualified GGUF.Tokenizer as T

import Control.Monad (unless, when)
import Data.Char (ord)
import Data.IORef
import Data.Int (Int64)
import Data.List (isSuffixOf)
import Foreign.Ptr (Ptr)
import System.Environment (getArgs)
import System.IO (hFlush, stdout, stderr, hPutStrLn)

foreign import ccall "mt_greedy_token"
    greedy :: Ptr Float -> Int64 -> IO Int64

bad :: String -> IO a
bad = ioError . userError

natural :: String -> Maybe Integer
natural s
    | not (null s) && all (\c -> c >= '0' && c <= '9') s =
        Just (read s)
    | otherwise = Nothing

parseTokens :: String -> Maybe [Integer]
parseTokens s = case break (== ',') s of
    (a, []) -> fmap (:[]) (natural a)
    (a, _:rest) -> (:) <$> natural a <*> parseTokens rest

-- MicroHs getArgs returns the original UTF-8 bytes.
-- Preserve them instead of encoding them again.
encodeCLI :: T.Tokenizer -> String -> IO [Integer]
encodeCLI tokenizer =
    T.encodeUTF8 tokenizer . map (fromIntegral . ord)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,"--tokens",ts,"--steps",ns,"--mode",ms] ->
            case (parseTokens ts, natural ns, ms) of
                (Just ids, Just steps, "float") ->
                    run path ids steps FloatActivation
                (Just ids, Just steps, "dual") ->
                    run path ids steps DualInt8Activation
                _ -> usage

        [path,"--encode",prompt] ->
            withMappedModel path $ \m ->
                T.withTokenizer m $ \t ->
                    encodeCLI t prompt >>= print

        [path,"--prompt",prompt,"--steps",ns,"--mode",ms] ->
            case (natural ns, ms) of
                (Just steps, "float") ->
                    textRun path prompt steps FloatActivation
                (Just steps, "dual") ->
                    textRun path prompt steps DualInt8Activation
                _ -> usage

        _ -> usage
  where
    usage = bad "usage: generate-gguf MODEL --tokens ID,ID,... or --prompt TEXT, then --steps N --mode float|dual; or --encode TEXT"

run :: FilePath -> [Integer] -> Integer -> ComputeMode -> IO ()
run path tokens steps mode =
    withMappedModel path $ \m ->
        generate m tokens steps mode
            (\t -> putStrLn ("token=" ++ show t) >> hFlush stdout)
            putStrLn

textRun :: FilePath -> String -> Integer -> ComputeMode -> IO ()
textRun path prompt steps mode =
    withMappedModel path $ \m ->
        T.withTokenizer m $ \t -> do
            ids <- encodeCLI t prompt
            generate m ids steps mode
                (T.emitToken t)
                (\s -> T.finishText t >> hPutStrLn stderr s)

generate m tokens steps mode output status = do
    let desc = mappedDescriptor m

    spec <- readSpec desc

    eos <- case lookupMetadata "tokenizer.ggml.eos_token_id" desc of
        Just (MetadataEntry _ _ (VUnsigned n)) ->
            return (toInteger n)
        _ -> bad "missing unsigned EOS token metadata"

    let vocab = vocabulary spec
        cap = toInteger (length tokens) + max 0 (steps-1)

    unless
        ( eos < vocab
        && all (\t -> t >= 0 && t < vocab) tokens
        && cap <= context spec
        && not (null tokens)
        )
        (bad "invalid token or context capacity")

    next <- newIORef Nothing

    let emit name n b = when ("_logits" `isSuffixOf` name) $ do
            unless
                ( n == vocab
                && n <= bufferCapacity b
                && n <= toInteger (maxBound :: Int64)
                )
                (bad "invalid logits size")

            t <- withBufferPtr b $ \p ->
                greedy p (fromInteger n)

            unless (t >= 0)
                (bad "nonfinite or empty logits")

            writeIORef next (Just (toInteger t))

        loop session remaining =
            if remaining == 0
                then status "stop=length"
                else do
                    v <- readIORef next
                    t <- maybe (bad "missing logits") return v

                    if t == eos
                        then status "stop=eos"
                        else do
                            output t

                            if remaining == 1
                                then status "stop=length"
                                else do
                                    writeIORef next Nothing
                                    decodeToken session t
                                    loop session (remaining-1)

    withDecoderSessionLogged (hPutStrLn stderr) mode m cap emit $ \session -> do
        prefill session tokens
        loop session steps
