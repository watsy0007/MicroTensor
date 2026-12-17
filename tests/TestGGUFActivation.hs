module TestGGUFActivation where
import GGUF.Activation
import GGUF.Backend
import GGUF.Mapped
import GGUF.Storage
import GGUF.Operations
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Storable (peekElemOff, pokeElemOff)
check :: Bool -> IO ()
check b = unless b (ioError (userError "activation test failed"))
reject :: IO () -> IO ()
reject a = do
    r <- try a :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> check False
main :: IO ()
main = do
    fb <- selectBackend FloatActivation
    ib <- selectBackend Int8Activation
    putStrLn (backendName fb ++ " / " ++ backendName ib)
    escaped <- withMappedModel "build/gguf-fixtures/mixed-rows.gguf" $ \m -> do
        q <- openStorageView m "q8"
        f <- openStorageView m "f32"
        withFloatBuffer 64 $ \x -> withFloatBuffer 3 $ \y -> withActivationWorkspace 96 $ \ws -> do
            withBufferPtr x $ \p -> forM_ [0..63] $ \j -> pokeElemOff p j 1
            withBufferPtr y $ \p -> pokeElemOff p 2 123
            reject (quantizedMatVecInto ib q ws y)
            quantizeInto 64 x ws
            forM_ [1..3 :: Int] $ \_ -> do
                quantizedMatVecInto ib q ws y
                withBufferPtr y $ \p -> do
                    a <- peekElemOff p 0; b <- peekElemOff p 1; s <- peekElemOff p 2
                    check (abs (a-24)<0.001 && abs (b+64)<0.001 && s==123)
            floatMatVecInto fb q x y
            floatMatVecInto fb f x y
            reject (quantizedMatVecInto fb q ws y)
            reject (quantizedMatVecInto ib f ws y)
            reject (quantizeInto 96 x ws)
            reject (quantizedMatVecInto ib q ws y)
            quantizeInto 32 x ws
            reject (quantizedMatVecInto ib q ws y)
            dead <- withActivationWorkspace 64 return
            reject (quantizeInto 64 x dead)
            reject (quantizedMatVecInto ib q dead y)
        return q
    withFloatBuffer 64 $ \x -> withFloatBuffer 2 $ \y -> withActivationWorkspace 64 $ \ws -> do
        withBufferPtr x $ \p -> forM_ [0..63] $ \j -> pokeElemOff p j 1
        quantizeInto 64 x ws
        reject (quantizedMatVecInto ib escaped ws y)
    forM_ [DualInt8Activation, OutlierInt8Activation] $ \mode -> do
        backend <- selectBackend mode
        withMappedModel "build/gguf-fixtures/mixed-rows.gguf" $ \m -> do
            q <- openStorageView m "q8"
            f <- openStorageView m "f32"
            withFloatBuffer 64 $ \x -> withFloatBuffer 3 $ \y -> do
                withBufferPtr x $ \p -> forM_ [0..63] $ \j -> pokeElemOff p j 1
                dead <- withActivationWorkspaceMode mode 96 $ \ws -> do
                    reject (quantizedMatVecInto backend q ws y)
                    quantizeInto 64 x ws
                    reject (quantizedMatVecInto ib q ws y)
                    reject (quantizedMatVecInto backend f ws y)
                    withBufferPtr y $ \p -> pokeElemOff p 2 123
                    forM_ [1..3 :: Int] $ \_ -> do
                        quantizedMatVecInto backend q ws y
                        withBufferPtr y $ \p -> do
                            a <- peekElemOff p 0; b <- peekElemOff p 1; c <- peekElemOff p 2
                            check (abs (a-24)<0.001 && abs (b+64)<0.001 && c==123)
                    reject (quantizeInto 96 x ws)
                    reject (quantizedMatVecInto backend q ws y)
                    quantizeInto 64 x ws
                    withBufferPtr x $ \p -> pokeElemOff p 0 (0/0)
                    reject (quantizeInto 64 x ws)
                    reject (quantizedMatVecInto backend q ws y)
                    return ws
                reject (quantizeInto 64 x dead)
                reject (quantizedMatVecInto backend q dead y)
        putStrLn (backendName backend ++ " workspace passed")
    putStrLn "M4.2.5.5 activation workspace passed"
