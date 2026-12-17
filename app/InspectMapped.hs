module InspectMapped where
import GGUF.Mapped
import GGUF.Model
import GGUF.Layout
import System.Environment (getArgs)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path report
        ["--checksum",name,path] -> withMappedModel path $ \m -> do
            report m
            h <- tensorChecksum m name
            putStrLn ("checksum_fnv1a64=" ++ show h)
        _ -> ioError (userError "usage: inspect-mapped [--checksum NAME] model.gguf")
  where
    report m = do
        let d = mappedDescriptor m
        putStrLn ("mapped_bytes=" ++ show (modelFileBytes d))
        putStrLn ("tensor_count=" ++ show (length (ranges (modelLayout d))))
        putStrLn "layout_validation=passed"
