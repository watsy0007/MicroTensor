module TestGGUFOperations where
import GGUF.Mapped
import GGUF.Storage
import GGUF.Operations
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Storable (peekElemOff, pokeElemOff)
check :: Bool -> IO ()
check b = unless b (ioError (userError "operations test failed"))
reject :: IO () -> IO ()
reject a = do
    r <- try a :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> check False
main :: IO ()
main = do
    forM_ [0,-1,2^64] $ \n -> reject (withFloatBuffer n (\_ -> return ()))
    escaped <- withMappedModel "build/gguf-fixtures/mixed-rows.gguf" $ \m -> do
        q <- openStorageView m "q8"
        f <- openStorageView m "f32"
        h <- openStorageView m "f16"
        withFloatBuffer 129 $ \buf -> do
            withBufferPtr buf $ \p -> pokeElemOff p 128 123
            readRowsInto q 0 2 buf
            withBufferPtr buf $ \p -> do
                forM_ [0..127] $ \i -> do
                    x <- peekElemOff p i
                    let scale = [0.5,-2,0,4] !! (i `div` 32)
                    check (x == scale * fromIntegral (i `mod` 32 - 16))
                x <- peekElemOff p 128
                check (x == 123)
            readRowsInto f 0 2 buf
            withBufferPtr buf $ \p -> forM_ [0..127] $ \i -> do
                x <- peekElemOff p i
                check (x == fromIntegral (i-64))
            embeddingLookup q 1 buf
            withBufferPtr buf $ \p -> do
                x <- peekElemOff p 32
                check (x == -64)
            embeddingLookup f 1 buf
            withBufferPtr buf $ \p -> do
                x <- peekElemOff p 63
                check (x == 63)
            forM_ [(-1,1),(0,0),(0,-1),(1,2),(2^64,1)] $ \(a,b) -> reject (readRowsInto q a b buf)
            reject (readRowInto h 0 buf)
            withFloatBuffer 63 $ \small -> reject (readRowInto q 0 small)
            dead <- withFloatBuffer 64 return
            reject (readRowInto q 0 dead)
        return q
    withFloatBuffer 64 $ \buf -> reject (readRowInto escaped 0 buf)
    putStrLn "M4.2.3 tensor operations tests passed"
