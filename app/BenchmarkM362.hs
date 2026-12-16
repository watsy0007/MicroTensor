module BenchmarkM362 where
import BatchGraph
import Checkpoint
import Llama
import Tensor
import qualified StorageCPU as S
import Profile
import System.Environment (getArgs)
import Control.Monad (unless, replicateM_)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path,bsz,ns,rs] -> withCheckpoint path $ \c wg bs -> do
            let b = read bsz :: Int; n = read ns :: Int; r = read rs :: Int
                m = modelDim c; k = kvHeads c * (m `div` queryHeads c)
                key = 1 + maximum (0:map fst bs)
                g = do
                    w <- wg
                    x <- external [b,m] key
                    let l = head (layers w)
                    qkv <- projectQKV c l x
                    f <- feedForward c l x
                    return (qkv ++ [f])
            unless (b>0 && b<=contextLength c && n>0 && r>0 && validShape [b,m]) (error "invalid benchmark sizes")
            a <- now
            case S.compileMany g of
                Left e -> error e
                Right p -> S.forcePlan p `seq` S.withBuffer (b*m) (\x ->
                    S.withBuffer (b*m) $ \q -> S.withBuffer (b*k) $ \kb ->
                    S.withBuffer (b*k) $ \v -> S.withBuffer (b*m) $ \f ->
                    S.writeBuffer x [fromIntegral (i `mod` 19-9)/10 | i <- [0..b*m-1]] >>
                    S.withPersistentBindings p ((key,x):bs) (\s -> do
                        z <- now
                        metric "batch" b
                        metric "init_s" (seconds a z)
                        metric "arena_elements" (S.arenaElements p)
                        metric "kernel_count" (S.kernelCount p)
                        mapM_ (\i -> do
                            t <- now
                            replicateM_ n (S.runPersistentManyInto s [q,kb,v,f])
                            u <- now
                            metric "trial" i
                            metric "elapsed_s" (seconds t u)
                            metric "rows_s" (fromIntegral b * fromIntegral n / seconds t u)) [0..r]
                        peakRSS >>= metric "peak_rss_bytes"))
        _ -> error "usage: benchmark-m362 MODEL BATCH ITERATIONS REPEATS"
  where metric k v = putStrLn (k++"="++show v)
