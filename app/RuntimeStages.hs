{-# LANGUAGE ForeignFunctionInterface #-}
module RuntimeStages where
import Checkpoint
import KVCache
import Tensor
import Llama
import NN (linear, rmsnorm)
import qualified StorageCPU as S
import Profile
import Data.Int (Int64)
import System.Environment (getArgs)
foreign import ccall "mt_current_rss" currentRSS :: IO Int64
snap :: String -> IO ()
snap name = do
    r <- currentRSS
    p <- peakRSS
    putStrLn (name ++ "_rss_bytes=" ++ show r)
    putStrLn (name ++ "_peak_bytes=" ++ show p)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> do
            snap "startup"
            withCheckpoint path $ \c w bs -> do
                snap "weights"
                withDecoder c w bs $ \d -> do
                    snap "decoder"
                    let g = do
                            ws <- w
                            x <- external [1,modelDim c] (1+maximum (0:map fst bs))
                            rmsnorm (normEps c) (finalNorm ws) x >>= linear (outputWeight ws)
                    case S.compile g of
                        Left e -> error e
                        Right plan -> do
                            putStrLn ("probe_arena_elements=" ++ show (S.arenaElements plan))
                            putStrLn ("probe_kernel_count=" ++ show (S.kernelCount plan))
                            snap "head_plan_probe"
                    mapM_ (\i -> do xs <- decode d i; force xs `seq` return ()) [1,2,471,123,456]
                    snap "five_tokens"
                snap "decoder_closed"
            snap "weights_closed"
        _ -> error "usage: runtime-stages MODEL"
  where
    force [] = ()
    force (x:xs) = x `seq` force xs
