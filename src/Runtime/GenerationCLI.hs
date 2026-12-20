module Runtime.GenerationCLI (bad, natural, parseTokens, encodeCLI, runCLI) where

import qualified GGUF.Tokenizer as T
import Data.Char (ord)
import GGUF.Mapped (MappedModel, withMappedModel)
import Runtime.Generation (generate)
import Runtime.Session (DecoderSession)
import Foreign.Ptr (Ptr)
import System.Environment (getArgs)
import System.IO (hFlush, stdout, stderr, hPutStrLn)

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


-- Backend selection is supplied by the entry point; parsing and output are shared.
runCLI :: String -> String
    -> (String -> Maybe (MappedModel -> Integer -> (Integer -> Ptr Float -> IO ()) -> (DecoderSession -> IO ()) -> IO ()))
    -> IO ()
runCLI flag choices select = do
    args <- getArgs
    case args of
        [path,"--tokens",ts,"--steps",ns,key,mode] | key == flag ->
            case (parseTokens ts, natural ns, select mode) of
                (Just ids, Just steps, Just prepare) ->
                    withMappedModel path $ \m ->
                        generate prepare m ids steps
                            (\t -> putStrLn ("token=" ++ show t) >> hFlush stdout)
                            putStrLn
                _ -> usage
        [path,"--encode",prompt] ->
            withMappedModel path $ \m ->
                T.withTokenizer m $ \t -> encodeCLI t prompt >>= print
        [path,"--prompt",prompt,"--steps",ns,key,mode] | key == flag ->
            case (natural ns, select mode) of
                (Just steps, Just prepare) ->
                    withMappedModel path $ \m ->
                        T.withTokenizer m $ \t -> do
                            ids <- encodeCLI t prompt
                            generate prepare m ids steps (T.emitToken t)
                                (\s -> T.finishText t >> hPutStrLn stderr s)
                _ -> usage
        _ -> usage
  where
    usage = bad ("usage: generate-gguf MODEL --tokens ID,ID,... or --prompt TEXT, then --steps N " ++ flag ++ " " ++ choices ++ "; or --encode TEXT")
