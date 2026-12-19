{-# LANGUAGE ForeignFunctionInterface #-}
module GenerateGGUFM643 where

import GGUF.Backend (ComputeMode(..))
import qualified Backend.TransformerCPU as CPU
import GGUF.Forward
import GGUF.Mapped
import GGUF.Operations
import qualified GGUF.Tokenizer as T

import Control.Monad (unless, when)
import Data.Char (ord)
import Data.List (isSuffixOf)
import System.Environment (getArgs, lookupEnv)
import System.IO (hFlush, stdout, stderr, hPutStrLn)

import Runtime.Generation (generate)
import qualified Backend.GeneratedCPU as G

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
        generate (prepare mode) m tokens steps
            (\t -> putStrLn ("token=" ++ show t) >> hFlush stdout)
            putStrLn

textRun :: FilePath -> String -> Integer -> ComputeMode -> IO ()
textRun path prompt steps mode =
    withMappedModel path $ \m ->
        T.withTokenizer m $ \t -> do
            ids <- encodeCLI t prompt
            generate (prepare mode) m ids steps
                (T.emitToken t)
                (\s -> T.finishText t >> hPutStrLn stderr s)

prepare mode m cap emit action = do
    choice <- lookupEnv "MT_KERNELS"
    open <- case choice of
        Nothing -> return CPU.withSession
        Just "native" -> return CPU.withSession
        Just "generated" -> return (CPU.withSessionKernels G.select)
        _ -> bad "invalid MT_KERNELS (native/generated)"
    hPutStrLn stderr ("kernels=" ++ maybe "native" id choice)
    open (hPutStrLn stderr) mode CPU.StrictPrecision False m cap trace action
  where
    trace name n b = when ("_logits" `isSuffixOf` name) $ do
        unless (n <= bufferCapacity b) (bad "invalid logits buffer")
        withBufferPtr b (emit n)
