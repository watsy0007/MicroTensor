module TestDynamicPrefix where
import Checkpoint
import KVCache
import Llama
import Tensor
import Attention
import qualified StorageCPU as S
import Control.Monad (unless)
import Control.Exception (try, SomeException)
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected failure"
main :: IO ()
main = do
    let g = do
            q <- input [1,2,2] [1,0,0,1]
            k <- input [3,1,2] [1,0,0,1,0,0]
            v <- input [3,1,2] [2,3,4,5,0/0,0/0]
            n <- external [] 42
            dynamicAttention n q k v
    case S.compile g of
        Left e -> error e
        Right p -> S.withBuffer 1 $ \n -> S.withPersistentBindings p [(42,n)] $ \s -> do
            S.writeBuffer n [1]
            a <- S.runPersistent s
            unless (a == [2,3,2,3]) (error "prefix tail read")
            S.writeBuffer n [2]
            b <- S.runPersistent s
            unless (all (\x -> x>2 && x<5) b) (error "prefix extent update")
            mapM_ (\x -> S.writeBuffer n [x] >> reject (S.runPersistent s)) [0,4,1.5,0/0]
            S.writeBuffer n [1]
            c <- S.runPersistent s
            unless (a==c) (error "failed extent recovery")
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.3 dynamic tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> withDynamicDecoder c w bs $ \d -> do
        let l=layerCount c; n=contextLength c; count=3*l+1
            verify ids = mapM_ (\k -> do
                let prefix=take k ids
                a <- decode d (last prefix)
                b <- loadedForward c w bs prefix
                let expected=drop ((k-1)*vocabSize c) b
                unless (length a==length expected && and (zipWith (\x y -> abs (x-y)<=1e-4+1e-4*abs y) a expected)) (error "dynamic logits mismatch")) [1..length ids]
        s0 <- planStats d
        unless (s0==PlanStats count 0 0 0 0) (error "initial plan count")
        verify (take n (cycle [1,3,2]))
        reject (decode d 1)
        reset d
        verify (take n (cycle [4,0,2]))
        s <- planStats d
        ss <- sessionStats d
        unless (s==PlanStats count (2*n*count) 0 0 0 && ss==SessionStats count 0 (2*n*count)) (error "dynamic reuse count")
        putStrLn ("OK M3.3 "++path)
