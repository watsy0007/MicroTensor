module BenchmarkM367 where
import Checkpoint
import KVCache
import Llama
import Profile
import System.Environment (getArgs)
import Control.Monad (unless)
import Data.IORef
import Data.List (foldl')
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,ps,ns,rs,mode] -> do
            let p = read ps :: Int; n = read ns :: Int; r = read rs :: Int
            let batch = read mode :: Int
            a <- now
            withCheckpoint path $ \c w bs -> do
                b <- now
                unless (p>0 && n>0 && r>0 && p<=contextLength c && n<=contextLength c-p && vocabSize c>471) (error ("invalid benchmark sizes: prefill=" ++ show p ++ " decode=" ++ show n ++ " max_context=" ++ show (contextLength c)))
                ref <- newIORef ([] :: [(String,(Int,Double))])
                withChunkedDecoderTimed (timed ref) batch c w bs $ \d prefill -> do
                    z <- now
                    metric "load_s" (seconds a b)
                    metric "decoder_init_s" (seconds b z)
                    planStats d >>= metric "initial_plan_stats"
                    sessionStats d >>= metric "initial_session_stats"
                    metric "mode" mode
                    mapM_ (trial ref prefill d p n) [0..r]
                    peakRSS >>= metric "peak_rss_bytes"
        _ -> error "usage: benchmark-m367 MODEL PROMPT DECODE REPEATS BATCH"
  where
    metric k v = putStrLn (k ++ "=" ++ show v)
    tokens = cycle [1,2,471,123,456]
    run _ d ids = mapM_ (\i -> decodeGreedy d i >>= \x -> x `seq` return ()) ids
    timed ref name io = do
        a <- now
        io
        b <- now
        let dt = seconds a b
        old <- readIORef ref
        let (n,t) = maybe (0,0) id (lookup name old)
            n1 = n+1; t1 = t+dt
        n1 `seq` t1 `seq` writeIORef ref ((name,(n1,t1)):filter ((/=name) . fst) old)
    trial ref prefill d p n i = do
        writeIORef ref []
        reset d
        a <- now
        prefill (take p tokens)
        b <- now
        run "native-argmax" d (take n (drop p tokens))
        c <- now
        metric "trial" i
        metric "prefill_s" (seconds a b)
        metric "decode_s" (seconds b c)
        metric "prefill_tok_s" (fromIntegral p / seconds a b)
        metric "decode_tok_s" (fromIntegral n / seconds b c)
        phases <- readIORef ref
        mapM_ (\(name,(count,t)) -> do
            metric (name ++ "_calls") count
            metric (name ++ "_s") t) phases
        metric "unattributed_prefill_s" (seconds a b - foldl' (\z (_,(_,t)) -> z+t) 0 phases)
        planStats d >>= metric "plan_stats"
        sessionStats d >>= metric "session_stats"

