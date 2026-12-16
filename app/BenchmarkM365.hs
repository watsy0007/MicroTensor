module BenchmarkM365 where
import BatchAttention
import qualified StorageCPU as S
import Profile
import System.Environment (getArgs)
import Control.Monad (unless,replicateM_)
import Foreign.Marshal.Array (copyArray,advancePtr)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [bs,rs,mode] -> do
            let b=read bs :: Int; r=read rs :: Int; cap=256; h=6; d=48; w=h*d
            unless (b>0 && b<=cap && cap `mod` b==0 && r>0 && mode `elem` ["row","batch"]) (error "invalid arguments")
            S.withBuffer (b*w) $ \q -> S.withBuffer (cap*w) $ \k -> S.withBuffer (cap*w) $ \v -> S.withBuffer (b*w) $ \o ->
                S.withBuffer w $ \qr -> S.withBuffer w $ \orow -> withBatchAttention cap b h h d $ \bp -> withBatchAttention cap 1 h h d $ \rp -> do
                    S.writeBuffer q (replicate (b*w) 0.01)
                    S.writeBuffer k (replicate (cap*w) 0.02)
                    S.writeBuffer v (replicate (cap*w) 0.5)
                    let row start i = do
                            S.withPtr q (b*w) $ \a -> S.withPtr qr w $ \z -> copyArray z (advancePtr a (i*w)) w
                            runBatchAttention rp (start+i) qr k v orow
                            S.withPtr orow w $ \a -> S.withPtr o (b*w) $ \z -> copyArray (advancePtr z (i*w)) a w
                        run start = if mode=="batch" then runBatchAttention bp start q k v o else mapM_ (row start) [0..b-1]
                    putStrLn ("mode="++mode++" batch="++show b)
                    mapM_ (\i -> do
                        t <- now
                        replicateM_ 10 (mapM_ run [0,b..cap-1])
                        u <- now
                        let dt=seconds t u
                        putStrLn ("trial="++show i++" elapsed_s="++show dt++" rows_s="++show (2560/dt))) [0..r]
                    xs <- S.readBuffer o (b*w)
                    unless (all (\x -> abs (x-0.5)<1e-4) xs) (error "attention mismatch")
                    peakRSS >>= print
        _ -> error "usage: benchmark-m365 BATCH REPEATS row|batch"
