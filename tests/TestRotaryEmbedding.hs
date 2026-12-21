module TestRotaryEmbedding where
import BatchGraph
import Checkpoint
import Llama
import Tensor
import Attention (rope)
import qualified StorageCPU as S
import Control.Monad (unless)

main :: IO ()
main = do
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.6.3 rope tests passed"
  where
    test path = withCheckpoint path $ \c wg bs -> do
        let m = modelDim c; h = queryHeads c; j = kvHeads c; d = m `div` h
            cap = contextLength c; key = 1 + maximum (0:map fst bs)
            close a b = length a == length b && and (zipWith (\x y -> abs (x-y) <= 1e-4+1e-4*abs y) a b)
            reject x = case x of Left _ -> return (); Right _ -> error "invalid rope accepted"
            ref pos row = do
                let g = do
                        w <- wg
                        x <- input [1,m] row
                        xs <- projectQKV c (head (layers w)) x
                        case xs of
                            [q,k,v] -> do
                                qr <- rope (ropeBase c) pos q
                                kr <- rope (ropeBase c) pos k
                                return [qr,kr,v]
                            _ -> failGraph "reference arity"
                case S.compileMany g of
                    Left e -> error e
                    Right p -> S.withBuffer m $ \q -> S.withBuffer (j*d) $ \k -> S.withBuffer (j*d) $ \v ->
                        S.withPersistentBindings p bs $ \s -> do
                            S.runPersistentManyInto s [q,k,v]
                            sequence [S.readBuffer q m,S.readBuffer k (j*d),S.readBuffer v (j*d)]
            verify b = do
                let g = do
                        w <- wg
                        x <- external [b,m] key
                        co <- external [b,1,d `div` 2,1] (key+1)
                        si <- external [b,1,d `div` 2,1] (key+2)
                        projectQKVRope c (head (layers w)) co si x
                    rows = [[fromIntegral ((i*7+t*3) `mod` 19-9)/10 | i <- [0..m-1]] | t <- [0..b-1]]
                case S.compileMany g of
                    Left e -> error e
                    Right p -> S.withBuffer (b*m) $ \x -> S.withBuffer (b*d `div` 2) $ \co -> S.withBuffer (b*d `div` 2) $ \si ->
                        S.withBuffer (b*m) $ \q -> S.withBuffer (b*j*d) $ \k -> S.withBuffer (b*j*d) $ \v ->
                        S.withPersistentBindings p ((key,x):(key+1,co):(key+2,si):bs) $ \s -> do
                            unless (S.outputShapes p == [[b,h,d],[b,j,d],[b,j,d]]) (error "rope output shapes")
                            S.writeBuffer x (concat rows)
                            mapM_ (\start -> case ropeRows c start b of
                                Left e -> error e
                                Right (cs,ss) -> do
                                    S.writeBuffer co cs
                                    S.writeBuffer si ss
                                    S.runPersistentManyInto s [q,k,v]
                                    actual <- sequence [S.readBuffer q (b*m),S.readBuffer k (b*j*d),S.readBuffer v (b*j*d)]
                                    expected <- sequence [ref (start+t) row | (t,row) <- zip [0..] rows]
                                    unless (and (zipWith close actual [concat [r !! i | r <- expected] | i <- [0..2]])) (error "batch rope mismatch")) [0,cap-b,0]
        reject (ropeRows c (-1) 1)
        reject (ropeRows c cap 1)
        reject (ropeRows c 0 0)
        reject (ropeRows c 1 cap)
        mapM_ verify [b | b <- [1,2,3,cap], b <= cap]
        putStrLn ("OK M3.6.3 "++path)
