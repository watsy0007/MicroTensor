{-# LANGUAGE ForeignFunctionInterface #-}
module Profile (now, peakRSS, seconds) where
import Data.Int (Int64)
foreign import ccall "mt_now_ns" clock :: IO Int64
foreign import ccall "mt_peak_rss_bytes" peakRSS :: IO Int64
now :: IO Int64
now = do
    t <- clock
    if t < 0 then error "monotonic clock failed" else return t
seconds :: Int64 -> Int64 -> Double
seconds a b = fromIntegral (b-a) / 1000000000

