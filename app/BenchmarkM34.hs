module BenchmarkM34 where
import Checkpoint
import KVCache
import Llama
import Profile
import System.Environment (getArgs)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,ps,ns,rs] -> do
            let p = read ps :: Int; n = read ns :: Int; r = read rs :: Int
            a <- now
            withCheckpoint path $ \c w bs -> do
                b <- now
                unless (p>0 && n>0 && r>0 && p<=contextLength c && n<=contextLength c-p && vocabSize c>471) (error ("invalid benchmark sizes: prefill=" ++ show p ++ " decode=" ++ show n ++ " max_context=" ++ show (contextLength c)))
                withMultiDecoder c w bs $ \d -> do
                    z <- now
                    metric "load_s" (seconds a b)
                    metric "decoder_init_s" (seconds b z)
                    planStats d >>= metric "initial_plan_stats"
                    sessionStats d >>= metric "initial_session_stats"
                    mapM_ (trial d p n) [0..r]
                    peakRSS >>= metric "peak_rss_bytes"
        _ -> error "usage: benchmark-m34 MODEL PROMPT DECODE REPEATS"
  where
    metric k v = putStrLn (k ++ "=" ++ show v)
    tokens = cycle [1,2,471,123,456]
    -- Force every returned logit, without sorting or sampling.
    force [] = ()
    force (x:xs) = x `seq` force xs
    run _ [] = return ()
    run d (i:is) = do
        xs <- decode d i
        force xs `seq` run d is
    trial d p n i = do
        reset d
        a <- now
        run d (take p tokens)
        b <- now
        run d (take n (drop p tokens))
        c <- now
        metric "trial" i
        metric "prefill_s" (seconds a b)
        metric "decode_s" (seconds b c)
        metric "prefill_tok_s" (fromIntegral p / seconds a b)
        metric "decode_tok_s" (fromIntegral n / seconds b c)
        planStats d >>= metric "plan_stats"
        sessionStats d >>= metric "session_stats"

