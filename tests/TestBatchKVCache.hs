module TestBatchKVCache where
import BatchKV
import qualified StorageCPU as S
import Control.Monad (unless)
import Control.Exception (try, SomeException)

reject :: IO () -> IO ()
reject io = do
    r <- try io :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "invalid KV write accepted"

main :: IO ()
main = do
    mapM_ test [3,6,12]
    putStrLn "M3.6.4 KV tests passed"
  where
    test width = S.withBuffer (7*width) $ \kc -> S.withBuffer (7*width) $ \vc ->
        S.withBuffer (7*width) $ \k -> S.withBuffer (7*width) $ \v -> do
            let xs = map fromIntegral [1..7*width]; ys = map negate xs
                zeros = replicate (7*width) 0
                check a b = do
                    x <- S.readBuffer kc (7*width); y <- S.readBuffer vc (7*width)
                    unless (x == a && y == b) (error "KV contents mismatch")
                expected start n zs = replicate (start*width) 0 ++ take (n*width) zs ++ replicate ((7-start-n)*width) 0
            S.writeBuffer k xs; S.writeBuffer v ys
            mapM_ (\(start,n) -> do
                S.writeBuffer kc zeros; S.writeBuffer vc zeros
                writeKVRows 7 width start n kc vc k v
                check (expected start n xs) (expected start n ys)) [(0,1),(2,3),(6,1),(0,7)]
            reject (writeKVRows 7 width 6 2 kc vc k v)
            reject (writeKVRows 7 width (-1) 1 kc vc k v)
            reject (writeKVRows 7 width 0 0 kc vc k v)
            reject (writeKVRows 7 width 0 1 kc kc k v)
            reject (writeKVRows 7 width 0 1 kc vc kc v)
            S.withBuffer 1 $ \small -> reject (writeKVRows 7 width 0 1 kc vc k small)
            check xs ys
            S.writeBuffer kc zeros; S.writeBuffer vc zeros
            writeKVRows 7 width 0 3 kc vc k v
            writeKVRows 7 width 3 4 kc vc k v
            check (take (3*width) xs ++ take (4*width) xs) (take (3*width) ys ++ take (4*width) ys)
