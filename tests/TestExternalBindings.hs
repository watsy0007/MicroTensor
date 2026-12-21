module TestExternalBindings where
import Checkpoint
import KVCache
import Llama
import Tensor
import qualified StorageCPU as S
import Control.Monad (unless)

main :: IO ()
main = do
    -- One immutable plan, two independent external bindings.
    case S.compile (external [2] 42 >>= \x -> add x x) of
        Left e -> error e
        Right p -> S.forcePlan p `seq` S.withBuffer 2 (\a -> S.withBuffer 2 $ \b -> do
            S.writeBuffer a [1,2]
            S.writeBuffer b [3,4]
            x <- S.withBorrowedBindings p [(42,a)] S.runSession
            y <- S.withBorrowedBindings p [(42,b)] S.runSession
            unless (x == [2,4] && y == [6,8]) (error "runtime binding mismatch"))
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.1 plan tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> do
        let l = layerCount c
            n = contextLength c
            verify dec ids = mapM_ (\k -> do
                let prefix = take k ids
                a <- decode dec (last prefix)
                b <- loadedForward c w bs prefix
                let expected = drop ((k-1)*vocabSize c) b
                unless (length a == length expected && and (zipWith (\x y -> abs (x-y) <= 1e-4 + 1e-4*abs y) a expected)) (error "M3.1 logits mismatch")) [1..length ids]
        withDecoderCache n c w bs $ \dec -> do
            s0 <- planStats dec
            unless (planCompileCount s0 == 2*l+1) (error "static compile count")
            verify dec (take n (cycle [1,3,2]))
            s1 <- planStats dec
            unless (planCompileCount s1 == 2*l+1+n*l && attentionCacheMisses s1 == n) (error "cold compile count")
            reset dec
            verify dec (take n (cycle [4,0,2]))
            s2 <- planStats dec
            unless (planCompileCount s2 == planCompileCount s1 && attentionCacheHits s2 == n && planExecuteCount s2 == 2*n*(3*l+1)) (error "warm plan reuse")
        withDecoderCache 1 c w bs $ \dec -> do
            verify dec [1,2]
            reset dec
            verify dec [3]
            s <- planStats dec
            unless (cachedPositions s == 1 && attentionCacheMisses s == 3 && planCompileCount s == 5*l+1) (error "cache eviction")
        putStrLn ("OK M3.1 " ++ path)
