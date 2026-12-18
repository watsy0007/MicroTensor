{-# LANGUAGE ForeignFunctionInterface #-}

module BenchmarkAttentionProfile where

import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped

import Control.Monad (unless, forM_)
import Data.Int (Int64)
import Data.IORef
import System.Environment (getArgs)

foreign import ccall "mt455_attention_report"
    attentionReport :: IO ()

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

main :: IO ()
main = do
    args <- getArgs

    case args of
        [path, mode, context, decode, trials] -> do
            check "invalid mode"
                (mode == "float" || mode == "dual")

            let cm = if mode == "dual"
                     then DualInt8Activation
                     else FloatActivation

            run path cm
                (read context)
                (read decode)
                (read trials)

        _ -> ioError (userError
            "expected MODEL MODE CONTEXT DECODE TRIALS")

run :: FilePath
    -> ComputeMode
    -> Integer
    -> Integer
    -> Integer
    -> IO ()
run path mode context count trials = do
    check "context" (context >= 1)
    check "decode count" (count >= 1)
    check "trials" (trials >= 2)

    let capacity = context + count

        -- Fixed deterministic tokens.
        -- Valid for both target model vocabularies.
        prompt = take (fromInteger context)
            (cycle [17,42,100,200,1,0,31,71])

        continuation = take (fromInteger count)
            (cycle [42,17,71,31,200,100,0,1])

        silent _ _ _ = return ()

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

        tInit <- now

        withDecoderSession mode m capacity silent $ \s -> do
            tReady <- now
            metric "session_init_ms" (elapsed tInit tReady)

            -- Cold first logits, before warmup.
            tFirst <- now
            decodeToken s 17
            tFirstDone <- now

            metric "cold_ttfl_ms"
                (elapsed tFirst tFirstDone)

            forM_ [0..trials-1] $ \trial -> do
                tReset <- now
                resetDecoder s
                tResetDone <- now

                -- Warm TTFL.
                tWarm <- now
                decodeToken s 17
                tWarmDone <- now

                resetDecoder s

                tPrefill <- now
                prefill s prompt
                tPrefillDone <- now

                p <- decoderPosition s
                check "prefill position" (p == context)

                tDecode <- now
                forM_ continuation (decodeToken s)
                tDecodeDone <- now

                q <- decoderPosition s
                check "decode position" (q == capacity)

                let prefillMs = elapsed tPrefill tPrefillDone
                    decodeMs = elapsed tDecode tDecodeDone

                putStrLn ("trial=" ++ show trial)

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

    attentionReport
    putStrLn "M455 PERSISTENT BENCHMARK: PASS"
