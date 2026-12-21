module TestRuntimeLifecycle where
import Checkpoint
import KVCache
import Tensor
import qualified StorageCPU as S
import Control.Exception (try, SomeException)
import Control.Monad (unless)
import Control.Concurrent (forkIO)
import Control.Concurrent.MVar

reject :: IO a -> IO ()
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected exception"
checkIO :: Bool -> String -> IO ()
checkIO ok msg = unless ok (error msg)
main :: IO ()
main = do
    b <- S.withBuffer 2 return
    reject (S.readBuffer b 1)
    S.withBuffer 2 $ \x -> do
        reject (S.withPtr x 2 (\_ -> error "injected callback failure"))
        S.writeBuffer x [1,2]
        ys <- S.readBuffer x 2
        checkIO (ys == [1,2]) "buffer lock not restored"
    case S.compile (scalar 1) of
        Left e -> error e
        Right p -> do
            s <- S.withSession p return
            reject (S.runSession s)
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3 lifecycle tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> do
        d <- withDecoder c w bs return
        reject (position d)
        reject (reset d)
        reject (decode d 1)
        reject (withDecoder c w bs (\_ -> error "injected scope failure"))
        withDecoder c w bs $ \x -> do
            a <- decode x 1
            reject (decode x (-1))
            p <- position x
            checkIO (p == 1) "failed token advanced position"
            reset x
            b <- decode x 1
            checkIO (a == b) "reset changed logits"
            reset x
            done1 <- newEmptyMVar
            done2 <- newEmptyMVar
            let worker done = do
                    r <- try (decode x 1) :: IO (Either SomeException [Float])
                    putMVar done r
            _ <- forkIO (worker done1)
            _ <- forkIO (worker done2)
            r1 <- takeMVar done1
            r2 <- takeMVar done2
            case (r1,r2) of
                (Right u,Right v) -> do
                    p2 <- position x
                    checkIO (p2 == 2) "concurrent position mismatch"
                    reset x
                    q <- decode x 1
                    r <- decode x 1
                    checkIO ((u==q && v==r)||(u==r && v==q)) "concurrent logits mismatch"
                _ -> error "concurrent decode failed"
        putStrLn ("OK lifecycle " ++ path)
