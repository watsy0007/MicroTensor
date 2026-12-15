module TestKVM2 where
import Checkpoint
import KVCache
import Llama
import Control.Monad (unless)
import Control.Exception (try, SomeException)

main :: IO ()
main = do
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M2.5 tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> withDecoder c w bs $ \dec -> do
        let ids = [1,3,2,1,4]
            verify prefix = do
                a <- decode dec (last prefix)
                b <- loadedForward c w bs prefix
                let expected = drop ((length prefix-1)*vocabSize c) b
                unless (length a == length expected && and (zipWith (\x y -> abs (x-y) <= 1e-4 + 1e-4*abs y) a expected)) (error ("logits mismatch: " ++ show (a,expected)))
        mapM_ (\n -> verify (take n ids)) [1..length ids]
        n <- position dec
        unless (n == contextLength c) (error "position mismatch")
        rejected (decode dec 0)
        reset dec
        rejected (decode dec (-1))
        p <- position dec
        unless (p == 0) (error "failed decode advanced position")
        verify [4]
        verify [4,2]
        putStrLn ("OK cache prefix/reset/bounds " ++ path)
    rejected io = do
        r <- try io :: IO (Either SomeException [Float])
        case r of Left _ -> return (); Right _ -> error "expected rejection"
