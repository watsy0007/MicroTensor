module TestSamplingM35 where
import Checkpoint
import KVCache
import Llama
import Sampler
import qualified StorageCPU as S
import Control.Monad (unless)
import Control.Exception (try, SomeException)
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected failure"
main :: IO ()
main = do
    S.withBuffer 4 $ \b -> do
        let xs = [2,3,3,-1]
        S.writeBuffer b xs
        S.withPtr b 4 $ \p -> do
            a <- S.nativeArgmax p 4
            unless (a==1) (error "argmax tie")
            mapM_ (\cfg@(Sampling t k q) -> mapM_ (\seed -> do
                z <- S.nativeSample p 4 t k q seed
                unless (z==sample cfg seed xs) (error "sampling mismatch")) [-7,0,1,42,123456]) [Sampling 0 0 1,Sampling 1 0 1,Sampling 0.7 2 0.8,Sampling 1 1 1]
            reject (S.nativeSample p 4 (-1) 0 1 1)
        S.writeBuffer b [1,0/0,2,3]
        S.withPtr b 4 $ \p -> reject (S.nativeArgmax p 4)
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.5 sampling tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> withMultiDecoder c w bs $ \d -> do
        let ids=take (contextLength c) (cycle [1,3,2]); cfg=Sampling 0.8 3 0.9
        xs <- mapM (decode d) ids
        reset d
        ys <- mapM (decodeGreedy d) ids
        unless (ys==map (fst . sample (Sampling 0 0 1) 1) xs) (error "greedy mismatch")
        reset d
        zs <- mapM (decodeSample d cfg 42) ids
        unless (zs==map (sample cfg 42) xs) (error "sample mismatch")
        reset d
        mapM_ (decodeForward d) (init ids)
        lastLogits <- decode d (last ids)
        unless (lastLogits==last xs) (error "forward-only state mismatch")
        reject (decodeForward d 1)
        s <- planStats d
        let count=2*layerCount c+1
        unless (s==PlanStats count (4*length ids*count) 0 0 0) (error "plan count")
        putStrLn ("OK M3.5 "++path)
