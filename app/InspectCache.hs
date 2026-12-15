module InspectCache where
import Checkpoint
import KVCache
import Llama
import System.Environment (getArgs)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        path:tokens@(_:_) -> withCheckpoint path $ \c w bs -> withDecoder c w bs $ \dec -> do
            let ids = map read tokens :: [Int]
            putStrLn ("KV bytes: " ++ show (cacheBytes c))
            mapM_ (\n -> do
                let prefix = take n ids
                a <- decode dec (last prefix)
                b <- loadedForward c w bs prefix
                let expected = drop ((n-1)*vocabSize c) b
                    diffs = zipWith (\x y -> abs (x-y)) a expected
                unless (length a == length expected && and (zipWith (\x y -> abs (x-y) <= 1e-3 + 1e-3*abs y) a expected)) (error "cached/full logits mismatch")
                putStrLn (show (n,maximum diffs))) [1..length ids]
        _ -> error "usage: inspect-cache MODEL TOKEN..."
