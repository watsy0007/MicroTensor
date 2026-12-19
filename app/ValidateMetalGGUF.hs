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
        [path] -> withMappedModel path $ \m -> do
            let emit n p = do
                    rc <- writeF32 p (fromInteger n)
                    unless (rc == 0) (ioError (userError "logits write failed"))
                    putStrLn ("logits=" ++ show n)
            withMetalSession m 3 emit $ \session -> do
                prefill session [0,1,17]
                pos <- decoderPosition session
                unless (pos == 3) (ioError (userError "position mismatch"))
                resetDecoder session
                prefill session [0,1,17]
            putStrLn "M5.4 METAL GGUF: PASS"
        _ -> ioError (userError "usage: validate-metal-gguf MODEL")
