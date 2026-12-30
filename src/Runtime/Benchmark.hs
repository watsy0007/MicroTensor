{-# LANGUAGE ForeignFunctionInterface #-}
module Runtime.Benchmark (run, check) where
import GGUF.Mapped
import qualified GGUF.Architecture as G
import Runtime.Session
import Control.Monad (unless, forM_)
import Data.Int (Int64)
import Data.IORef
import System.Environment (lookupEnv)
foreign import ccall "mt455_peak_rss" peakRSS :: IO Int64
foreign import ccall "mt455_now_ns"
    nowNative :: IO Int64

now :: IO Int64
now = do
    t <- nowNative
    unless (t >= 0)
        (ioError (userError "monotonic clock failed"))
    return t

check :: String -> Bool -> IO ()
check name ok =
    unless ok (ioError (userError name))

elapsed :: Int64 -> Int64 -> Double
elapsed a b = fromIntegral (b-a) / 1000000

metric :: String -> Double -> IO ()
metric name x =
    putStrLn (name ++ "=" ++ show x)

report :: String -> [(String,Integer)] -> [(String,Integer)] -> IO ()
report scope before after = do
    check "profile schema" (map fst before == map fst after)
    forM_ (zip before after) $ \((name,a),(_,b)) -> do
        check "profile counter decreased" (b >= a)
        putStrLn ("profile." ++ scope ++ "." ++ name ++ "=" ++ show (b-a))

run :: FilePath
    -> (MappedModel -> Integer -> (DecoderSession -> IO ()) -> IO ())
    -> Integer
    -> Integer
    -> Integer
    -> IO ()
run path prepare context count trials = do
    check "context" (context >= 1)
    check "decode count" (count >= 1)
    check "trials" (trials >= 2)

    mode <- lookupEnv "MT_PREFILL_LOGITS"
    check "invalid MT_PREFILL_LOGITS" (mode `elem` [Nothing, Just "all", Just "last"])
    let logitsMode = if mode == Just "last" then LastLogits else AllLogits
    putStrLn ("prefill_logits=" ++ show logitsMode)
    let capacity = context + count

    putStrLn ("context=" ++ show context)
    putStrLn ("decode_count=" ++ show count)
    putStrLn ("capacity=" ++ show capacity)
    putStrLn ("trials=" ++ show trials)

    mappingEnd <- newIORef 0
    sessionEnd <- newIORef 0

    tLoad <- now

    withMappedModel path $ \m -> do
        tMapped <- now
        metric "load_ms" (elapsed tLoad tMapped)

        spec <- G.readSpec (mappedDescriptor m)
        check "context exceeds model capacity" (capacity <= G.context spec)
        -- Keep the original inputs for large models and fit the same
        -- deterministic sequence into small character vocabularies.
        let token i = i `mod` G.vocabulary spec
            prompt = take (fromInteger context) (cycle (map token [17,42,100,200,1,0,31,71]))
            continuation = take (fromInteger count) (cycle (map token [42,17,71,31,200,100,0,1]))
            first = token 17
        sum prompt `seq` sum continuation `seq` first `seq` return ()
        tInit <- now

        prepare m capacity $ \s -> do
            tReady <- now
            metric "session_init_ms" (elapsed tInit tReady)

            -- Cold first logits, before warmup.
            coldBefore <- decoderProfile s
            tFirst <- now
            decodeToken s first
            tFirstDone <- now
            coldAfter <- decoderProfile s

            report "cold" coldBefore coldAfter
            metric "cold_ttfl_ms"
                (elapsed tFirst tFirstDone)

            forM_ [0..trials-1] $ \trial -> do
                tReset <- now
                resetDecoder s
                tResetDone <- now

                -- Warm TTFL.
                warmBefore <- decoderProfile s
                tWarm <- now
                decodeToken s first
                tWarmDone <- now
                warmAfter <- decoderProfile s

                resetDecoder s

                prefillBefore <- decoderProfile s
                tPrefill <- now
                prefillWith logitsMode s prompt
                tPrefillDone <- now
                prefillAfter <- decoderProfile s

                p <- decoderPosition s
                check "prefill position" (p == context)

                decodeBefore <- decoderProfile s
                tDecode <- now
                forM_ continuation (decodeToken s)
                tDecodeDone <- now
                decodeAfter <- decoderProfile s

                q <- decoderPosition s
                check "decode position" (q == capacity)

                let prefillMs = elapsed tPrefill tPrefillDone
                    decodeMs = elapsed tDecode tDecodeDone

                putStrLn ("trial=" ++ show trial)

                report "warm" warmBefore warmAfter
                report "prefill" prefillBefore prefillAfter
                report "decode" decodeBefore decodeAfter

                metric "reset_ms"
                    (elapsed tReset tResetDone)

                metric "warm_ttfl_ms"
                    (elapsed tWarm tWarmDone)

                metric "prefill_ms" prefillMs
                metric "decode_ms" decodeMs

                metric "prefill_tok_s"
                    (fromIntegral context * 1000 / prefillMs)

                metric "decode_tok_s"
                    (fromIntegral count * 1000 / decodeMs)

            tEnd <- now
            writeIORef sessionEnd tEnd

        tClosed <- now
        tEnd <- readIORef sessionEnd

        metric "session_close_ms" (elapsed tEnd tClosed)

        tMapEnd <- now
        writeIORef mappingEnd tMapEnd

    tDone <- now
    tMapEnd <- readIORef mappingEnd

    metric "mapping_close_ms" (elapsed tMapEnd tDone)

    peak <- peakRSS
    putStrLn ("peak_rss_bytes=" ++ show peak)
    putStrLn "M455 PERSISTENT BENCHMARK: PASS"
