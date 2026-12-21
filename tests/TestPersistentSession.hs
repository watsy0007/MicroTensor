module TestPersistentSession where
import Checkpoint
import KVCache
import Llama
import Tensor
import qualified StorageCPU as S
import Control.Monad (unless)
import Control.Exception (try, SomeException)
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected failure"
main :: IO ()
main = do
    case S.compile (external [2] 42 >>= \x -> add x x) of
        Left e -> error e
        Right p -> S.withBuffer 2 $ \a -> S.withBuffer 2 $ \b -> do
            escaped <- S.withPersistentBindings p [(42,a)] $ \s -> do
                S.writeBuffer a [1,2]
                S.runPersistentInto s b
                x <- S.readBuffer b 2
                S.writeBuffer a [3,4]
                y <- S.runPersistent s
                unless (x == [2,4] && y == [6,8]) (error "persistent update")
                reject (S.runPersistentInto s a)
                return s
            reject (S.runPersistent escaped)
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.2 session tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> withDecoderCache 0 c w bs $ \d -> do
        let l = layerCount c
        a <- sessionStats d
        unless (a == SessionStats (2*l+1) 0 0) (error "initial sessions")
        x <- decode d 1
        _ <- decode d 2
        reset d
        y <- decode d 1
        unless (x == y) (error "reset output")
        b <- sessionStats d
        unless (b == SessionStats (2*l+1) (3*l) (3*(2*l+1))) (error "session reuse counts")
        putStrLn ("OK M3.2 " ++ path)
