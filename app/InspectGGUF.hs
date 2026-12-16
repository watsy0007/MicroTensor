module InspectGGUF where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import qualified GGUF.Tensor as T
import qualified GGUF.Layout as L
import qualified GGUF.Model as M
import Data.IORef
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        ["--help"] -> putStrLn usage
        ["--summary",path] -> summary Native path
        ["--tensor",name,path] -> namedTensor Native name path
        ["--metadata",key,path] -> namedMetadata Native key path
        ["--reader",mode,"--summary",path] -> parseMode mode >>= \m -> summary m path
        ["--reader",mode,"--validate",path] -> parseMode mode >>= \m -> inspectLayoutMode m path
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
        _ -> ioError (userError usage)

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
inspectLayout = inspectLayoutMode Native

inspectLayoutMode :: ReaderMode -> FilePath -> IO ()
inspectLayoutMode mode path = withReaderMode mode path $ \r -> do
    l <- L.readLayout r
    putStrLn ("alignment=" ++ show (L.alignment l))
    putStrLn ("tensor_info_end=" ++ show (L.descriptorEnd l))
    putStrLn ("tensor_data_start=" ++ show (L.dataStart l))
    putStrLn ("tensor_count=" ++ show (length (L.ranges l)))
    putStrLn ("known_tensor_bytes=" ++ show (L.payloadBytes l))
    putStrLn ("gap_bytes=" ++ show (L.gapBytes l))
    putStrLn ("trailing_bytes=" ++ show (L.trailingBytes l))
    putStrLn "layout_validation=passed (payload contents not checked)"

usage :: String
usage = "usage: inspect-gguf [--header | --tensors | --validate | --summary | --tensor NAME | --metadata KEY | --reader MODE] model.gguf\nMODE: reference | fixed | buffered | native\n--reader MODE may precede --summary or --validate"

parseMode :: String -> IO ReaderMode
parseMode s = case s of
    "reference" -> return Reference
    "fixed" -> return FixedWidth
    "buffered" -> return Buffered
    "native" -> return Native
    _ -> ioError (userError "unknown reader mode")

summary :: ReaderMode -> FilePath -> IO ()
summary mode path = do
    m <- M.inspectModel mode path
    let h = M.modelHeader m; l = M.modelLayout m
    putStrLn ("version=" ++ show (ggufVersion h))
    putStrLn ("file_bytes=" ++ show (M.modelFileBytes m))
    putStrLn ("metadata_count=" ++ show (metadataCount h))
    putStrLn ("tensor_count=" ++ show (tensorCount h))
    putStrLn ("tensor_info_offset=" ++ show (M.modelTensorInfoOffset m))
    putStrLn ("tensor_info_end=" ++ show (L.descriptorEnd l))
    putStrLn ("alignment=" ++ show (L.alignment l))
    putStrLn ("tensor_data_start=" ++ show (L.dataStart l))
    putStrLn ("known_tensor_bytes=" ++ show (L.payloadBytes l))
    putStrLn ("gap_bytes=" ++ show (L.gapBytes l))
    putStrLn ("trailing_bytes=" ++ show (L.trailingBytes l))
    mapM_ (\(ty,n,b) -> putStrLn ("type=" ++ show ty ++ " count=" ++ show n ++ " bytes=" ++ show b)) (M.typeStats m)
    putStrLn "layout_validation=passed (payload contents not checked)"

namedTensor :: ReaderMode -> String -> FilePath -> IO ()
namedTensor mode name path = do
    m <- M.inspectModel mode path
    case M.lookupTensor name m of
        Nothing -> ioError (userError ("tensor not found: " ++ name))
        Just r -> do
            putStrLn (show (L.rangeTensor r))
            putStrLn ("absolute_offset=" ++ show (L.rangeStart r))
            putStrLn ("bytes=" ++ show (L.rangeBytes r))

namedMetadata :: ReaderMode -> String -> FilePath -> IO ()
namedMetadata mode key path = do
    m <- M.inspectModel mode path
    case M.lookupMetadata key m of
        Nothing -> ioError (userError ("metadata not found: " ++ key))
        Just e -> printEntry e
