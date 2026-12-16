module InspectGGUF where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> inspect path True
        ["--header",path] -> inspect path False
        _ -> ioError (userError "usage: inspect-gguf [--header] model.gguf")

inspect :: FilePath -> Bool -> IO ()
inspect path body = withReader path $ \r -> do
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
