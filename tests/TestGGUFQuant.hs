module TestGGUFQuant where
import GGUF.Mapped
import GGUF.Quant
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Storable (peekElemOff)
check :: Bool -> IO ()
check b = unless b (ioError (userError "Q8 row test failed"))
main :: IO ()
main = do
    withMappedModel "build/gguf-fixtures/q8-rows.gguf" $ \m -> do
        forM_ [(0,0.5,-2),(1,0,4)] $ \(row,a,b) ->
            withDequantizedQ8Row m "q8" row $ \n p -> do
                check (n == 64)
                forM_ [0..63] $ \i -> do
                    x <- peekElemOff p i
                    check (x == fromIntegral (i `mod` 32 - 16) * (if i < 32 then a else b))
        forM_ [-1,2] $ \row -> do
            result <- try (withDequantizedQ8Row m "q8" row (\_ _ -> return ())) :: IO (Either IOException ())
            case result of
                Left _ -> return ()
                Right _ -> check False
    putStrLn "M4.2.1 Q8 row tests passed"
