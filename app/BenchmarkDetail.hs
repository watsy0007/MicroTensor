module BenchmarkDetail where
import Checkpoint
import KVCache
import Llama
import Profile
import qualified DetailProfile as P
import Sampler
import System.Environment (getArgs)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,promptCount,decodeCount,repeats] -> do
            let p = read promptCount :: Int; n = read decodeCount :: Int; r = read repeats :: Int
            start <- now
            withCheckpoint path $ \c w bs -> do
                loaded <- now
                weights <- P.stat 16 0
                metric "weights_bytes" weights
                unless (p>0 && n>0 && r>0 && p<=contextLength c && n<=contextLength c-p) (error "invalid benchmark sizes")
                let ids = take p (cycle [1,2,471,123,456])
                unless (all (<vocabSize c) ids) (error "benchmark token outside vocabulary")
                withDecoder c w bs $ \d -> do
                    ready <- now
                    metric "load_s" (seconds start loaded)
                    metric "decoder_init_s" (seconds loaded ready)
                    metric "kv_bytes" (cacheBytes c)
                    mapM_ (trial d ids n) [0..r]
                    rss <- peakRSS
                    metric "peak_rss_bytes" rss
        _ -> error "usage: benchmark-m2 MODEL PROMPT_COUNT DECODE_COUNT REPEATS"
  where
    metric k v = putStrLn (k ++ "=" ++ show v)
    prefill d [i] = decode d i
    prefill d (i:is) = decode d i >> prefill d is
    prefill _ [] = error "empty prompt"
    step d 0 xs = return xs
    step d n xs = do
        let (i,_) = sample (Sampling 0 0 1) 42 xs
        ys <- decode d i
        step d (n-1) ys
    trial d ids n i = do
        reset d
        P.resetProfile
        a <- now
        xs <- prefill d ids
        b <- now
        let (first,_) = sample (Sampling 0 0 1) 42 xs
        first `seq` return ()
        c <- now
        ys <- decode d first >>= step d (n-1)
        z <- now
        metric "trial" i
        metric "prefill_s" (seconds a b)
        metric "ttft_compute_s" (seconds a c)
        metric "decode_s" (seconds c z)
        metric "prefill_tok_s" (fromIntegral (length ids) / seconds a b)
        metric "decode_tok_s" (fromIntegral n / seconds c z)
        metric "final_logits_count" (length ys)
        P.reportProfile

