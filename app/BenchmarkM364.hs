module BenchmarkM364 where
import BatchKV
import qualified StorageCPU as S
import Profile
import System.Environment (getArgs)
import Control.Monad (unless, replicateM_)
import Foreign.Marshal.Array (copyArray, advancePtr)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [bs,rs,mode] -> do
            let b = read bs :: Int; r = read rs :: Int; width = 288; cap = 256
            unless (b>0 && b<=cap && cap `mod` b==0 && r>0 && mode `elem` ["row","batch"]) (error "invalid benchmark arguments")
            S.withBuffer (cap*width) $ \kc -> S.withBuffer (cap*width) $ \vc ->
                S.withBuffer (b*width) $ \k -> S.withBuffer (b*width) $ \v -> do
                    S.writeBuffer k (replicate (b*width) 1)
                    S.writeBuffer v (replicate (b*width) 2)
                    let row dst src start = mapM_ (\i -> S.withPtr src (b*width) $ \a -> S.withPtr dst (cap*width) $ \z -> copyArray (advancePtr z ((start+i)*width)) (advancePtr a (i*width)) width) [0..b-1]
                        run start = if mode == "batch" then writeKVRows cap width start b kc vc k v else row kc k start >> row vc v start
                    mapM_ (\i -> do
                        t <- now
                        replicateM_ 100 (mapM_ run [0,b..cap-1])
                        u <- now
                        let dt = seconds t u
                        putStrLn ("trial="++show i++" elapsed_s="++show dt++" rows_s="++show (25600/dt)++" logical_GB_s="++show (25600*fromIntegral width*8/1e9/dt))) [0..r]
                    x <- S.readBuffer kc (cap*width); y <- S.readBuffer vc (cap*width)
                    unless (all (==1) x && all (==2) y) (error "KV benchmark mismatch")
                    peakRSS >>= print
        _ -> error "usage: benchmark-m364 BATCH REPEATS row|batch"
