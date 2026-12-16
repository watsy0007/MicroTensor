module InspectGGUF where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import qualified GGUF.Tensor as T
import qualified GGUF.Layout as L
import Data.IORef
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        ["--validate",path] -> inspectLayout path
        ["--tensors",path] -> inspectTensors path
        [path] -> inspect Native path True
        ["--header",path] -> inspect Buffered path False
        ["--reader",mode,path] -> case mode of
            "reference" -> inspect Reference path True
            "fixed" -> inspect FixedWidth path True
            "buffered" -> inspect Buffered path True
            "native" -> inspect Native path True
            _ -> ioError (userError "unknown reader mode")
        _ -> ioError (userError "usage: inspect-gguf [--validate | --tensors | --header | --reader reference|fixed|buffered|native] model.gguf")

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

-- Opt-in descriptor scan preserves existing metadata benchmark output.
inspectTensors :: FilePath -> IO ()
inspectTensors path = withReaderMode Native path $ \r -> do
    h <- readHeader r
    scanMetadata r (metadataCount h) (\_ -> return ())
    start <- position r
    putStrLn ("tensor_info_offset=" ++ show start)
    total <- newIORef (0 :: Integer)
    unknown <- newIORef (0 :: Integer)
    T.scanTensors r (tensorCount h) $ \t -> do
        putStrLn (show t ++ " bytes=" ++ maybe "unknown" show (T.tensorBytes t))
        case T.tensorBytes t of
            Just n -> readIORef total >>= writeIORef total . (+n)
            Nothing -> readIORef unknown >>= writeIORef unknown . (+1)
    end <- position r
    bytes <- readIORef total
    missing <- readIORef unknown
    putStrLn ("tensor_info_end=" ++ show end)
    putStrLn ("known_tensor_bytes=" ++ show bytes)
    putStrLn ("unknown_tensor_count=" ++ show missing)
    putStrLn "descriptor scan only; alignment and payload not validated"

inspectLayout :: FilePath -> IO ()
inspectLayout path = withReaderMode Native path $ \r -> do
    l <- L.readLayout r
    putStrLn ("alignment=" ++ show (L.alignment l))
    putStrLn ("tensor_info_end=" ++ show (L.descriptorEnd l))
    putStrLn ("tensor_data_start=" ++ show (L.dataStart l))
    putStrLn ("tensor_count=" ++ show (length (L.ranges l)))
    putStrLn ("known_tensor_bytes=" ++ show (L.payloadBytes l))
    putStrLn ("gap_bytes=" ++ show (L.gapBytes l))
    putStrLn ("trailing_bytes=" ++ show (L.trailingBytes l))
    putStrLn "layout_validation=passed (payload contents not checked)"
