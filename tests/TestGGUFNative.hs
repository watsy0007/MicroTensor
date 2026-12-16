module TestGGUFNative where
import GGUF.Reader
import GGUF
import GGUF.Metadata
import Control.Monad (forM_, unless)
import Control.Exception (try, IOException)
import Data.IORef

fixture n = "build/gguf-fixtures/" ++ n
check s b = unless b (error ("FAIL: " ++ s))
parse mode name = withReaderMode mode (fixture name) $ \r -> do
    h <- readHeader r
    ref <- newIORef []
    scanMetadata r (metadataCount h) (\v -> do
        vs <- readIORef ref
        writeIORef ref (v:vs))
    vs <- readIORef ref
    p <- position r
    return (vs,p)
main :: IO ()
main = do
    expected <- parse Reference "metadata.gguf"
    forM_ [Reference,FixedWidth,Buffered,Native] $ \mode -> do
        actual <- parse mode "metadata.gguf"
        check "metadata equality" (actual == expected)
        forM_ [("native-prefix",3),("native-payload",2),("native-large",3),("native-many",20000),("native-empty",0)] $ \(name,n) ->
            withReaderMode mode (fixture (name ++ ".bin")) $ \r -> do
                skipStringArray r n
                p <- position r
                check name (p == fileSize r-3)
                end <- readBytes r 3
                check "sentinel" (end == [69,78,68])
        forM_ ["native-bad-length","native-short","native-short-prefix"] $ \name -> do
            e <- try (withReaderMode mode (fixture (name ++ ".bin")) $ \r -> skipStringArray r 1) :: IO (Either IOException ())
            case e of Left _ -> return (); Right _ -> error ("accepted " ++ name)
    putStrLn "M4.1.2.1c native scanner tests passed"
