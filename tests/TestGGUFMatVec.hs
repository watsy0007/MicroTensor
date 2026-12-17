module TestGGUFMatVec where
import GGUF.Mapped
import GGUF.Storage
import GGUF.Operations
import GGUF.MatVec
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Storable (peekElemOff, pokeElemOff)
check :: Bool -> IO ()
check b = unless b (ioError (userError "matvec test failed"))
reject :: IO () -> IO ()
reject a = do
    r <- try a :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> check False
main :: IO ()
main = do
    escaped <- withMappedModel "build/gguf-fixtures/mixed-rows.gguf" $ \m -> do
        q <- openStorageView m "q8"
        f <- openStorageView m "f32"
        h <- openStorageView m "f16"
        withFloatBuffer 64 $ \x -> withFloatBuffer 3 $ \y -> do
            withBufferPtr x $ \p -> forM_ [0..63] $ \i -> pokeElemOff p i 1
            withBufferPtr y $ \p -> pokeElemOff p 2 123
            forM_ [(q,24,-64),(f,-2080,2016)] $ \(v,a,b) -> do
                matVecInto v x y
                withBufferPtr y $ \p -> do
                    u <- peekElemOff p 0
                    z <- peekElemOff p 1
                    s <- peekElemOff p 2
                    check (u == a && z == b && s == 123)
                dotRowInto v 1 x y
                withBufferPtr y $ \p -> peekElemOff p 0 >>= \z -> check (z == b)
            reject (matVecInto h x y)
            reject (matVecInto q x x)
            reject (dotRowInto q (-1) x y)
            reject (dotRowInto q 2 x y)
            withFloatBuffer 1 $ \small -> do
                reject (matVecInto q small y)
                reject (matVecInto q x small)
            dead <- withFloatBuffer 64 return
            reject (matVecInto q dead y)
        return q
    withFloatBuffer 64 $ \x -> withFloatBuffer 2 $ \y -> reject (matVecInto escaped x y)
    putStrLn "M4.2.4 matvec tests passed"
