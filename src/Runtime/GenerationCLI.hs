module Runtime.GenerationCLI (bad, natural, parseTokens, encodeCLI) where

import qualified GGUF.Tokenizer as T
import Data.Char (ord)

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

