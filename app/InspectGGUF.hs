module InspectGGUF where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> inspect Native path True
        ["--header",path] -> inspect Buffered path False
        ["--reader",mode,path] -> case mode of
            "reference" -> inspect Reference path True
            "fixed" -> inspect FixedWidth path True
            "buffered" -> inspect Buffered path True
            "native" -> inspect Native path True
            _ -> ioError (userError "unknown reader mode")
        _ -> ioError (userError "usage: inspect-gguf [--header | --reader reference|fixed|buffered|native] model.gguf")

inspect :: ReaderMode -> FilePath -> Bool -> IO ()
inspect mode path body = withReaderMode mode path $ \r -> do
    h <- readHeader r
    putStrLn "GGUF header (tensor body not validated)"
    putStrLn ("version=" ++ show (ggufVersion h))
    putStrLn ("tensor_count=" ++ show (tensorCount h))
    putStrLn ("metadata_count=" ++ show (metadataCount h))
    putStrLn ("file_bytes=" ++ show (fileSize r))
    putStrLn "metadata_offset=24"
    if body then do
        scanMetadata r (metadataCount h) printEntry
        p <- position r
        putStrLn ("tensor_info_offset=" ++ show p)
    else return ()

printEntry :: MetadataEntry -> IO ()
printEntry (MetadataEntry k t v) = putStrLn (k ++ " [" ++ show t ++ "] = " ++ show v)
