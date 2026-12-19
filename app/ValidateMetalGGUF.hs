{-# LANGUAGE ForeignFunctionInterface #-}
module ValidateMetalGGUF where
import Backend.TransformerMetal
import GGUF.Mapped
import Runtime.Session
import System.Environment (getArgs)
import Foreign.Ptr (Ptr)
import Foreign.C.Types (CInt)
import Data.Int (Int64)
import Control.Monad (unless)
foreign import ccall "mt_validate_write_f32" writeF32 :: Ptr Float -> Int64 -> IO CInt
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> run path [0,1,17]
        [path,ts] | not (null ts) && all (\c -> c >= '0' && c <= '9' || c == ',') ts ->
            case traverse natural (split ts) of
                Just ids -> run path ids
                Nothing -> bad
        _ -> bad
  where
    bad = ioError (userError "usage: validate-metal-gguf MODEL [ID,ID,...]")
    natural s = if null s then Nothing else Just (read s)
    split s = case break (== ',') s of
        (a,[]) -> [a]
        (a,_:b) -> a:split b
    run path ids = withMappedModel path $ \m -> do
            let emit n p = do
                    rc <- writeF32 p (fromInteger n)
                    unless (rc == 0) (ioError (userError "logits write failed"))
                    putStrLn ("logits=" ++ show n)
            withMetalSession m (toInteger (length ids)) emit $ \session -> do
                prefill session ids
                pos <- decoderPosition session
                unless (pos == toInteger (length ids)) (ioError (userError "position mismatch"))
                resetDecoder session
                prefill session ids
            putStrLn "M5.4 METAL GGUF: PASS"
