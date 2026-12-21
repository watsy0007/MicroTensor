module TestChunkedPrefill where
import Checkpoint
import KVCache
import Llama
import Control.Monad (unless)
import Control.Exception (try, SomeException)
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected failure"
main :: IO ()
main = do
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.6.6 chunk tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> do
        let n = contextLength c
            ids = take n (cycle [1,3,2])
            check label ok = unless ok (error ("chunk mismatch: "++path++" "++label))
            close a b = length a == length b && and (zipWith (\x y -> abs (x-y) <= 1e-4+1e-4*abs y) a b)
        mapM_ (\b -> withChunkedDecoder b c w bs $ \d prefill -> do
            mapM_ (\xs -> do
                reset d
                expected <- mapM (decode d) xs
                mapM_ (\p -> do
                    let label = "batch="++show b++" prefix="++show p++" "
                    reset d
                    reject (prefill [0,-1])
                    position d >>= check (label++"invalid input changed position") . (==0)
                    prefill (take p xs)
                    position d >>= check (label++"prefill position") . (==p)
                    actual <- mapM (decode d) (drop p xs)
                    check (label++"decode logits") (length actual == length (drop p expected) && and (zipWith close actual (drop p expected)))
                    reject (prefill [1])
                    position d >>= check (label++"overflow position") . (==n)) [0..n-1]
                reset d
                prefill xs
                position d >>= check ("batch="++show b++" full context position") . (==n)) [ids,reverse ids]) (filter (<=n) [1,2,3,n])
        putStrLn ("OK M3.6.6 "++path)
