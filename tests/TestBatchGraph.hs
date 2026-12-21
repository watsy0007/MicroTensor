module TestBatchGraph where
import BatchGraph
import Checkpoint
import Llama
import Tensor
import qualified StorageCPU as S
import Control.Monad (unless)

main :: IO ()
main = do
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.6.2 batch graph tests passed"
  where
    test path = withCheckpoint path $ \c wg bs -> do
        let m = modelDim c; h = queryHeads c; j = kvHeads c; d = m `div` h
            key = 1 + maximum (0:map fst bs)
            graph b = do
                w <- wg
                x <- external [b,m] key
                qkv <- projectQKV c (head (layers w)) x
                f <- feedForward c (head (layers w)) x
                return (qkv ++ [f])
            sizes = [m,j*d,j*d,m]
            run b rows = case S.compileMany (graph b) of
                Left e -> error e
                Right p -> S.withBuffer (b*m) $ \x ->
                    S.withBuffer (b*m) $ \q -> S.withBuffer (b*j*d) $ \k ->
                    S.withBuffer (b*j*d) $ \v -> S.withBuffer (b*m) $ \f ->
                    S.withPersistentBindings p ((key,x):bs) $ \s -> do
                        unless (S.outputShapes p == [[b,h,d],[b,j,d],[b,j,d],[b,m]]) (error "batch output shape")
                        mapM (\xs -> do
                            S.writeBuffer x xs
                            S.runPersistentManyInto s [q,k,v,f]
                            sequence [S.readBuffer buf (b*n) | (buf,n) <- zip [q,k,v,f] sizes]) rows
            close a b = length a == length b && and (zipWith (\x y -> abs (x-y) <= 1e-4+1e-4*abs y) a b)
            verify b = do
                let rows = [[fromIntegral ((i*7+t*3+s) `mod` 19-9)/10 | i <- [0..m-1]] | t <- [0..b-1], let s=0]
                    other = map (map (+0.17)) rows
                expected <- run 1 (rows++other)
                actual <- run b [concat rows,concat other]
                let join rs = [concat [r !! i | r <- rs] | i <- [0..3]]
                unless (and [and (zipWith close a e) | (a,e) <- zip actual [join (take b expected),join (drop b expected)]]) (error "batch row mismatch")
        mapM_ verify [b | b <- [1,2,3,contextLength c], b <= contextLength c]
        putStrLn ("OK M3.6.2 "++path)
