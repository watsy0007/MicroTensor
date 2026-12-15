module BaselineRuntime where
import Profile
main :: IO ()
main = do
    r <- peakRSS
    putStrLn ("peak_rss_bytes=" ++ show r)
