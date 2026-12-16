module InspectGGUF where
import GGUF
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> do
            (h, size) <- inspectHeader path
            putStrLn "GGUF header (body not validated)"
            putStrLn ("version=" ++ show (ggufVersion h))
            putStrLn ("tensor_count=" ++ show (tensorCount h))
            putStrLn ("metadata_count=" ++ show (metadataCount h))
            putStrLn ("file_bytes=" ++ show size)
            putStrLn "metadata_offset=24"
        _ -> ioError (userError "usage: inspect-gguf model.gguf")
