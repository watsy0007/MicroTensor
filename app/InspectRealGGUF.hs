module InspectRealGGUF where
import GGUF.Architecture
import GGUF.Mapped
import GGUF.Model
import GGUF.Layout
import GGUF.Tensor hiding (bad)
import System.Environment (getArgs)
import Control.Monad (unless)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path report
        _ -> bad "usage: inspect-real-gguf MODEL.gguf"

report :: MappedModel -> IO ()
report mapped = do
    let m = mappedDescriptor mapped
    putStrLn ("mapped_bytes=" ++ show (modelFileBytes m))
    mapM_ (\(t,n,b) -> putStrLn ("type=" ++ show t ++ " count=" ++ show n ++ " bytes=" ++ show b)) (typeStats m)
    s <- readSpec m
    let tied = case lookupTensor "output.weight" m of Nothing -> True; Just _ -> False
        specs = expectedWeights s tied
        errors = validateWeights m specs
    print s
    putStrLn ("output_tied=" ++ show tied)
    mapM_ (\r -> let t = rangeTensor r in putStrLn (tensorName t ++ " shape=" ++ show (tensorShape t) ++ " type=" ++ show (tensorType t) ++ " offset=" ++ show (rangeStart r) ++ " bytes=" ++ show (rangeBytes r))) (ranges (modelLayout m))
    mapM_ putStrLn errors
    unless (null errors) (bad "model schema validation failed")
    putStrLn "schema_validation=passed"
    putStrLn "payload_validation=not_performed"
