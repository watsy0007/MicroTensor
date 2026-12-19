{-# LANGUAGE ForeignFunctionInterface #-}
module GenerateMetalGGUF where

import GGUF.Mapped
import qualified GGUF.Tokenizer as T

import Data.Char (ord)
import System.Environment (getArgs)
import System.IO (hFlush, stdout, stderr, hPutStrLn)

import Runtime.Generation (generate)
import Backend.TransformerMetal (withMetalSession)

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
        [path,"--tokens",ts,"--steps",ns,"--backend",ms] ->
            case (parseTokens ts, natural ns, ms) of
                (Just ids, Just steps, "metal") ->
                    run path ids steps
                _ -> usage

        [path,"--encode",prompt] ->
            withMappedModel path $ \m ->
                T.withTokenizer m $ \t ->
                    encodeCLI t prompt >>= print

        [path,"--prompt",prompt,"--steps",ns,"--backend",ms] ->
            case (natural ns, ms) of
                (Just steps, "metal") ->
                    textRun path prompt steps
                _ -> usage

        _ -> usage
  where
    usage = bad "usage: generate-gguf MODEL --tokens ID,ID,... or --prompt TEXT, then --steps N --backend metal; or --encode TEXT"

run :: FilePath -> [Integer] -> Integer -> IO ()
run path tokens steps =
    withMappedModel path $ \m ->
        generate prepare m tokens steps
            (\t -> putStrLn ("token=" ++ show t) >> hFlush stdout)
            putStrLn

textRun :: FilePath -> String -> Integer -> IO ()
textRun path prompt steps =
    withMappedModel path $ \m ->
        T.withTokenizer m $ \t -> do
            ids <- encodeCLI t prompt
            generate prepare m ids steps
                (T.emitToken t)
                (\s -> T.finishText t >> hPutStrLn stderr s)

prepare m cap emit action = do
    hPutStrLn stderr "backend=metal"
    withMetalSession m cap emit action
