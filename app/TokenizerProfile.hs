{-# LANGUAGE ForeignFunctionInterface #-}
module TokenizerProfile where
import Checkpoint
import KVCache
import Llama
import Tokenizer
import Sampler
import Profile
import ByteOutput (putBytes)
import System.Environment (getArgs)
import System.IO (hPutStrLn, stderr)
import Data.Int (Int64)
import Control.Monad (unless)
foreign import ccall "mt_current_rss" currentRSS :: IO Int64

mark :: Int64 -> String -> IO ()
mark start name = do
    t <- now
    r <- currentRSS
    p <- peakRSS
    hPutStrLn stderr ("stage=" ++ name ++ " elapsed_s=" ++ show (seconds start t) ++ " rss_bytes=" ++ show r ++ " peak_bytes=" ++ show p)

forceList :: [a] -> ()
forceList [] = ()
forceList (x:xs) = x `seq` forceList xs

main :: IO ()
main = do
    args <- getArgs
    case args of
        [mode,model,tok,prompt,steps,temp,k,p,seed] -> do
            unless (mode `elem` ["startup","weights","load","encode","warm","decoder","prefill","sample","piece","emit"]) (error "invalid mode")
            start <- now
            mark start "startup"
            unless (mode == "startup") $ withCheckpoint model $ \c w bs -> do
                mark start "weights"
                unless (mode == "weights") $ do
                    t <- loadTokenizer tok (vocabSize c)
                    mark start "load"
                    unless (mode == "load") $ do
                        let ids = encode t prompt
                        forceList ids `seq` mark start "encode"
                        if mode == "warm" then do
                            let again = encode t (reverse (reverse prompt))
                            forceList again `seq` mark start "warm"
                            unless (ids == again) (error "encode mismatch")
                        else unless (mode == "encode") $ do
                            let n = read steps :: Int
                                cfg = Sampling (read temp) (read k) (read p)
                            unless (not (null ids) && n >= 0 && length ids <= contextLength c) (error "invalid prompt or steps")
                            withDecoder c w bs $ \d -> do
                                mark start "decoder"
                                unless (mode == "decoder") $ do
                                    let count = min n (contextLength c - length ids)
                                    mapM_ (prefillToken d) (if count == 0 then ids else init ids)
                                    mark start "prefill"
                                    unless (mode == "prefill") $ do
                                        actual <- loop mode t d cfg (read seed) (last ids) count 0
                                        mark start mode
                                        hPutStrLn stderr ("generated_tokens=" ++ show actual)
                                        if mode == "emit" then putBytes "\n" else return ()
                            mark start "decoder_closed"
                mark start "before_weights_close"
            mark start "finished"
        _ -> error "usage: tokenizer-profile MODE MODEL TOKENIZER PROMPT STEPS TEMP TOP_K TOP_P SEED"
  where
    loop _ _ _ _ _ _ 0 done = return done
    loop mode t d cfg seed prev n done = do
        (i,s) <- decodeSample d cfg seed prev
        if i == 2 then return done else do
            if mode == "sample" then return () else do
                let bytes = piece t prev i
                if mode == "emit" then putBytes bytes else forceList bytes `seq` return ()
            let next = done + 1
            next `seq` loop mode t d cfg s i (n-1) next
