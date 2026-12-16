module BenchmarkM363 where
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
        [path,bsz,ns,rs,mode] -> withCheckpoint path $ \c wg bs -> do
            let b = read bsz :: Int; n = read ns :: Int; r = read rs :: Int
                m = modelDim c; k = kvHeads c * (m `div` queryHeads c)
                d = m `div` queryHeads c
                key = 1 + maximum (0:map fst bs)
                g = do
                    w <- wg
                    x <- external [b,m] key
                    let l = head (layers w)
                    qkv <- if mode == "rope"
                        then do
                            co <- external [b,1,d `div` 2,1] (key+1)
                            si <- external [b,1,d `div` 2,1] (key+2)
                            projectQKVRope c l co si x
                        else projectQKV c l x
                    f <- feedForward c l x
                    return (qkv ++ [f])
            unless (mode `elem` ["plain","rope"] && b>0 && b<=contextLength c && n>0 && r>0 && validShape [b,m]) (error "invalid benchmark sizes")
            a <- now
            case S.compileMany g of
                Left e -> error e
                Right p -> S.forcePlan p `seq` S.withBuffer (b*m) (\x ->
                    S.withBuffer (b*d `div` 2) $ \co -> S.withBuffer (b*d `div` 2) $ \si ->
                    S.withBuffer (b*m) $ \q -> S.withBuffer (b*k) $ \kb ->
                    S.withBuffer (b*k) $ \v -> S.withBuffer (b*m) $ \f ->
                    S.writeBuffer x [fromIntegral (i `mod` 19-9)/10 | i <- [0..b*m-1]] >>
                    (case ropeRows c 0 b of
                        Left e -> error e
                        Right (cs,ss) -> S.writeBuffer co cs >> S.writeBuffer si ss) >>
                    S.withPersistentBindings p ((key,x):(if mode == "rope" then [(key+1,co),(key+2,si)] else [])++bs) (\s -> do
                        z <- now
                        metric "mode" mode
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
        _ -> error "usage: benchmark-m363 MODEL BATCH ITERATIONS REPEATS plain|rope"
  where metric k v = putStrLn (k++"="++show v)
