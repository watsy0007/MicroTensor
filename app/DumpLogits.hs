module DumpLogits where
import Checkpoint
import KVCache
import Llama
import System.Environment (getArgs)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        mode:path:tokens@(_:_) -> withCheckpoint path $ \c w bs -> do
            let ids = map read tokens :: [Int]
                v = vocabSize c
                dump p xs = do
                    unless (length xs == v) (error "invalid logits length")
                    mapM_ (\(i,x) -> putStrLn (show p ++ "\t" ++ show i ++ "\t" ++ show x)) (zip [0::Int ..] xs)
            unless (length ids <= contextLength c && all (\i -> i>=0 && i<v) ids) (error "invalid tokens")
            case mode of
                "full" -> do
                    xs <- loadedForward c w bs ids
                    unless (length xs == length ids*v) (error "invalid full logits length")
                    mapM_ (\p -> dump p (take v (drop (p*v) xs))) [0..length ids-1]
                "cache" -> withDecoder c w bs $ \d -> mapM_ (\(p,i) -> decode d i >>= dump p) (zip [0::Int ..] ids)
                _ -> error "invalid mode"
        _ -> error "usage: dump-logits full|cache MODEL TOKEN..."
