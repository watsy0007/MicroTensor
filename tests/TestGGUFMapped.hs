module TestGGUFMapped where
import GGUF.Mapped
import GGUF.Model
import GGUF.Reader
import GGUF.Layout
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Storable (peekByteOff)
import Data.Word (Word8, Word64)
check :: Bool -> IO ()
check b = unless b (ioError (userError "mapped test failed"))
main :: IO ()
main = do
    let path = "build/gguf-fixtures/layout-model.gguf"
    ref <- inspectModel Native path
    escaped <- withMappedModel path $ \m -> do
        check (mappedDescriptor m == ref)
        withTensorView m "a" $ \r p -> do
            check (rangeBytes r == 34)
            b <- peekByteOff p 0 :: IO Word8
            check (b == 0)
        h <- tensorChecksum m "a"
        check (h ==  13055558309906261613)
        return m
    result <- try (tensorChecksum escaped "a") :: IO (Either IOException Word64)
    case result of
        Left _ -> return ()
        Right _ -> check False
    forM_ ["layout-short.gguf","layout-overlap.gguf","missing.gguf"] $ \name -> do
        bad <- try (withMappedModel ("build/gguf-fixtures/" ++ name) (\_ -> return ())) :: IO (Either IOException ())
        case bad of
            Left _ -> return ()
            Right _ -> check False
    putStrLn "M4.1.6 GGUF mapped tests passed"
