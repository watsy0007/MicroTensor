{-# LANGUAGE ForeignFunctionInterface #-}
module Runtime.Acceptance (run, runArgs) where
import Runtime.Session
import GGUF.Mapped
import Foreign.Ptr (Ptr)
import Foreign.C.Types (CInt)
import Data.Int (Int64)
import Data.IORef
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)
import System.Environment (getArgs, lookupEnv)

foreign import ccall "mt_validate_f32" finite :: Ptr Float -> Int64 -> IO CInt
foreign import ccall "mt_validate_write_f32" dump :: Ptr Float -> Int64 -> IO CInt

check :: String -> Bool -> IO ()
check msg b = unless b (ioError (userError msg))
reject :: String -> IO () -> IO ()
reject msg action = do
    r <- try action :: IO (Either IOException ())
    case r of Left _ -> return (); Right _ -> check msg False

run :: (MappedModel -> Integer -> (Integer -> Ptr Float -> IO ()) -> (DecoderSession -> IO ()) -> IO ()) -> IO ()
run open = getArgs >>= \args -> runArgs args open

runArgs args open =
    case args of
        [path,vs] -> withMappedModel path $ \m -> do
            selective <- lookupEnv "MT_VALIDATE_SELECTIVE"
            let vocab = read vs :: Integer
                cap = 1024
                ids = [ (i*7919+17) `mod` vocab | i <- [0..cap-1]]
                checkpoints = [1,8,32,128,256,512,1024]
            count <- newIORef 0
            armed <- newIORef False
            saved <- newIORef Nothing
            let emit n p = do
                    failNow <- readIORef armed
                    check "injected callback failure" (not failNow)
                    check "vocabulary mismatch" (n == vocab)
                    rc <- finite p (fromInteger n)
                    check "nonfinite logits" (rc == 0)
                    i <- readIORef count
                    let j = i+1
                    writeIORef count j
                    if selective `elem` map Just ["kv","ffn-long","1","lm"] || j `elem` checkpoints then do
                        r <- dump p (fromInteger n)
                        check "write logits" (r == 0)
                    else return ()
                pos s expected = decoderPosition s >>= check "position mismatch" . (== expected)
                closed s = do
                    reject "closed position" (decoderPosition s >> return ())
                    reject "closed decode" (decodeToken s 0)
                    reject "closed reset" (resetDecoder s)
                    reject "closed prefill" (prefill s [])
                silent _ _ = return ()
            check "invalid vocabulary" (vocab > 0)
            if selective == Just "lm" then do
                -- Same 16 positions and prefill/decode boundary as ExportLM.
                let (prompt,rest) = splitAt 8 [i `mod` vocab | i <- [1..16]]
                open m 16 emit $ \s -> do
                    prefill s prompt
                    mapM_ (decodeToken s) rest
                    pos s 16
                    readIORef count >>= check "LM logits count" . (==16)
                putStrLn "LM LOGITS: PASS"
            else if selective == Just "kv" then do
                let tokens = take 17 ids
                open m 17 emit $ \s -> do
                    prefill s tokens
                    pos s 17
                    reject "decode beyond capacity" (decodeToken s 0)
                    reject "prefill beyond capacity" (prefill s [0])
                    pos s 17
                    resetDecoder s
                    prefillWith LastLogits s (take 8 tokens)
                    reject "partial overflow" (prefill s (replicate 10 0))
                    reject "invalid token" (decodeToken s vocab)
                    pos s 8
                    prefillWith LastLogits s (take 8 (drop 8 tokens))
                    decodeToken s (last tokens)
                    pos s 17
                    resetDecoder s
                    prefillWith LastLogits s (reverse tokens)
                    resetDecoder s
                    mapM_ (decodeToken s) (take 3 tokens)
                    pos s 3
                    readIORef count >>= check "KV callback count" . (== 24)
                putStrLn "KV PREFIX: PASS"
            else if selective == Just "ffn-long" then do
                -- One continuous KV history, then reset and repeat the first prefix.
                open m (cap+2) emit $ \s -> do
                    let extend a b = do
                            prefillWith LastLogits s (take (b-a) (drop a ids))
                            pos s (toInteger b)
                    extend 0 128
                    extend 128 512
                    extend 512 1024
                    decodeToken s 42
                    decodeToken s 17
                    pos s (cap+2)
                    resetDecoder s
                    extend 0 128
                    readIORef count >>= check "FFN long callback count" . (== 6)
                putStrLn "FFN LONG: PASS"
            else if selective == Just "1" then do
                -- Compare output rows externally, preserving the native float bytes.
                longBatch <- lookupEnv "MT_VALIDATE_LAYER_BATCH"
                let first = if longBatch == Just "1" then 35 else 8
                open m 64 emit $ \s -> do
                    let runMode mode = do
                            resetDecoder s
                            writeIORef count 0
                            prefillWith mode s (take first ids)
                            pos s (toInteger first)
                            prefillWith mode s (take 8 (drop first ids))
                            pos s (toInteger first + 8)
                            decodeToken s (ids !! (first+8))
                            pos s (toInteger first + 9)
                            readIORef count >>= check "selective callback count" . (== if mode == AllLogits then toInteger first + 9 else 3)
                    runMode AllLogits
                    runMode LastLogits
                putStrLn "SELECTIVE LOGITS: PASS"
            else do
                open m cap emit $ \s -> do
                    writeIORef saved (Just s)
                    check "capacity mismatch" (decoderCapacity s == cap)
                    reject "negative token" (decodeToken s (-1))
                    reject "invalid token" (decodeToken s vocab)
                    reject "invalid batch" (prefill s [0,vocab])
                    reject "oversize batch" (prefill s (replicate 1025 0))
                    pos s 0
                    forM_ [1,2 :: Integer] $ \_ -> do
                        writeIORef count 0
                        prefill s (take 256 ids)
                        pos s 256
                        forM_ (zip [257..cap] (drop 256 ids)) $ \(i,t) -> do
                            decodeToken s t
                            pos s i
                        readIORef count >>= check "callback count" . (== cap)
                        reject "full decode" (decodeToken s 0)
                        reject "full prefill" (prefill s [0])
                        pos s cap
                        resetDecoder s
                        pos s 0
                    putStrLn "CAPACITY / CONTINUOUS DECODE / RESET: PASS"
                readIORef saved >>= maybe (check "missing session" False) closed
                open m 8 emit $ \s -> do
                    writeIORef count 1024
                    decodeToken s 0
                    writeIORef armed True
                    reject "callback exception" (decodeToken s 1)
                    writeIORef armed False
                    reject "poisoned position" (decoderPosition s >> return ())
                    reject "poisoned decode" (decodeToken s 0)
                    reject "poisoned reset" (resetDecoder s)
                    reject "poisoned prefill" (prefill s [])
                reject "scope exception" $ open m 8 silent $ \s -> do
                    writeIORef saved (Just s)
                    decodeToken s 0
                    ioError (userError "injected scope failure")
                readIORef saved >>= maybe (check "missing session" False) closed
                forM_ [1..8 :: Integer] $ \_ -> open m 8 silent $ \s -> do
                    prefill s [0,1,17]
                    pos s 3
                putStrLn "LIFECYCLE: PASS"
                putStrLn "M552 RUNTIME: PASS"
        _ -> ioError (userError "usage: MODEL VOCAB")
