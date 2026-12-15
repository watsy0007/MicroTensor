{-# LANGUAGE ForeignFunctionInterface #-}
module DetailProfile (timed, record, resetProfile, reportProfile, trackedArray, currentRSS, stat) where
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Foreign.Marshal.Array (mallocArray)
import Foreign.Marshal.Alloc (free)
import Control.Exception (bracket)
import Profile (now)
foreign import ccall "mt_prof_add" add :: Int64 -> Int64 -> IO Int64
foreign import ccall "mt_prof_get" stat :: Int64 -> Int64 -> IO Int64
foreign import ccall "mt_prof_reset" clear :: IO Int64
foreign import ccall "mt_prof_mem" mem :: Int64 -> IO Int64
foreign import ccall "mt_prof_rss" currentRSS :: IO Int64
check r = if r == 0 then return () else error "profile counter failure"
record :: Int64 -> Int64 -> Int64 -> IO ()
record i a b = add i (b-a) >>= check
timed :: Int64 -> IO a -> IO a
timed i action = do
    a <- now
    x <- action
    b <- now
    record i a b
    return x
resetProfile = clear >>= check
trackedArray :: Int -> (Ptr Float -> IO a) -> IO a
trackedArray n = bracket acquire release where
    bytes = 4 * fromIntegral n
    acquire = do p <- mallocArray n; mem bytes >>= check; return p
    release p = do free p; mem (negate bytes) >>= check
reportProfile = do
    mapM_ report (zip [0..] ["decode","compile_forced","session_scope","session_callback","execute_commands","matmul","reduce","fused","copy","fill","logits_read","arena_bytes_sample","gather_copy","cache_append"])
    mapM_ memory (zip [16..] ["float_live_bytes","float_peak_bytes","float_alloc_count","float_free_count","arena_peak_bytes"])
    rss <- currentRSS
    putStrLn ("rss_bytes=" ++ show rss)
  where
    report (i,k) = do
        t <- stat i 0; n <- stat i 1
        putStrLn (k ++ (if i==11 then "_sum=" else "_ns=") ++ show t)
        putStrLn (k ++ "_count=" ++ show n)
    memory (i,k) = stat i 0 >>= \v -> putStrLn (k ++ "=" ++ show v)

