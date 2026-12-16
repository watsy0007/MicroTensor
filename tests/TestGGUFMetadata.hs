module TestGGUFMetadata where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)
import Data.IORef

fixture n = "build/gguf-fixtures/" ++ n
check label ok = unless ok (error ("FAIL: " ++ label))
parse name = withReader (fixture name) $ \r -> do
    h <- readHeader r
    scanMetadata r (metadataCount h) (\_ -> return ())
reject name = do
    result <- try (parse name) :: IO (Either IOException ())
    case result of
        Left _ -> return ()
        Right _ -> error ("accepted " ++ name)
main :: IO ()
main = do
    withReader (fixture "metadata.gguf") $ \r -> do
        h <- readHeader r
        ref <- newIORef []
        scanMetadata r (metadataCount h) (\(MetadataEntry _ _ v) -> do
            vs <- readIORef ref
            writeIORef ref (v:vs))
        vs <- fmap reverse (readIORef ref)
        check "scalar values" (take 12 vs == [VUnsigned 255, VSigned (-128), VUnsigned 65535, VSigned (-32768), VUnsigned 4294967295, VSigned (-2147483648), VFloat 1.5, VBool True, VUnsigned 18446744073709551615, VSigned (-9223372036854775808), VFloat (-2.25), VString "\x4e2d\x6587\x1f600"])
        case drop 12 vs of
            [VArray I32 3 _ 12, VArray Str 2 _ 19] -> return ()
            _ -> error "array descriptors"
        end <- readBytes r 3
        check "cursor" (end == [69,78,68])
    forM_ ["bad-type","bad-bool","bad-utf8","bad-length","bad-array","nested-array"] (\n -> reject (n ++ ".gguf"))
    len <- fmap read (readFile (fixture "metadata-length.txt")) :: IO Int
    forM_ [0..len-1] (\n -> reject ("meta-truncated-" ++ show n ++ ".gguf"))
    putStrLn "M4.1.2 GGUF metadata tests passed"
