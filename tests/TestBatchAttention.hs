module TestBatchAttention where
import BatchAttention
import qualified StorageCPU as S
import Control.Monad (unless)
import Control.Exception (try,SomeException)

main :: IO ()
main = do
    mapM_ test [1,2,4]
    putStrLn "M3.6.5 attention tests passed"
  where
    test j = S.withBuffer 24 $ \q -> S.withBuffer (7*j*3) $ \k -> S.withBuffer (7*j*3) $ \v -> S.withBuffer 24 $ \o ->
        withBatchAttention 7 2 4 j 3 $ \p -> do
            let run start = do
                    S.writeBuffer q (replicate 24 0)
                    S.writeBuffer k (replicate (7*j*3) 1)
                    S.writeBuffer v [if t>start+1 then 0/0 else fromIntegral (t*10+g*3+x) | t<-[0..6],g<-[0..j-1],x<-[0..2]]
                    runBatchAttention p start q k v o
                    ys <- S.readBuffer o 24
                    let expected = [fromIntegral ((start+r)*5+(a `div` (4 `div` j))*3+x) | r<-[0..1],a<-[0..3],x<-[0..2]]
                    unless (and (zipWith (\a b -> abs (a-b)<1e-4) ys expected)) (error "causal attention mismatch")
            mapM_ run [0,3,5,0]
            r <- try (runBatchAttention p 6 q k v o) :: IO (Either SomeException ())
            case r of Left _ -> return (); Right _ -> error "overflow accepted"
            r2 <- try (runBatchAttention p 0 q k v q) :: IO (Either SomeException ())
            case r2 of Left _ -> return (); Right _ -> error "alias accepted"
