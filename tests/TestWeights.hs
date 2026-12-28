module TestWeights where

import Compiler.Weights
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import GGUF.Architecture (readSpec, embeddingDim, feedForwardDim, epsilon)
import GGUF.Mapped (withMappedModel, mappedDescriptor)
import GGUF.Storage
import GGUF.Tensor (GGMLType(..))
import GGUF.Weight
import Model.FFN (ffn)
import Runtime.Storage (PhysicalLayout(..))
import System.Environment (getArgs)
import qualified Tensor as T

verify name ok = unless ok (ioError (userError name))
reject name action = do
    result <- try (action >> return ()) :: IO (Either IOException ())
    case result of
        Left _ -> return ()
        Right _ -> ioError (userError name)
failed (Left _) = True
failed _ = False

test path = do
    saved <- withMappedModel path $ \m -> do
        spec <- readSpec (mappedDescriptor m)
        let d = fromInteger (embeddingDim spec)
            f = fromInteger (feedForwardDim spec)
            open role = openWeight m ("blk.0.ffn_" ++ role ++ ".weight")
        ws <- mapM open ["norm","gate","up","down"]
        let [norm,gate,up,down] = ws
            bytes w = storageBytes (weightLayout w)
        verify "logical axes" (map weightShape ws == [[d],[f,d],[f,d],[d,f]])
        verify "norm" (storageType (weightLayout norm) == F32 && bytes norm == 4*toInteger d)
        forM_ [gate,up,down] $ \w -> do
            let l = weightLayout w
                n = toInteger d * toInteger f
            verify "matrix bytes" (case storageType l of
                Q8_0 -> blockElements l == 32 && blockBytes l == 34 && bytes w == n `div` 32 * 34
                F32 -> bytes w == n*4
                _ -> False)
            withRowBytes (weightResource w) (rowCount l-1) $ \size _ ->
                verify "mapped row" (size == rowBytes l)
        forM_ [1,8,32] $ \rows -> do
            let build [x] [n,g,u,o] = fmap (:[]) (ffn (realToFrac (epsilon spec)) n g u o x)
            p <- either error return (compileWeights [[rows,d]] ws build)
            verify "FFN bindings" (map fst (activeWeights p) == [1,2,3,4])
            verify "FFN output" (weightOutputs p == [[rows,d]] && workspaceElements p > 0)
        let tied [x] [g,_] = do
                y <- T.linearProjection g x
                z <- T.linearProjection g x
                return [y,z]
        p <- either error return (compileWeights [[1,d]] [gate,up] tied)
        verify "tied and dead slots" (map fst (activeWeights p) == [1]
            && weightOutputs p == [[1,f],[1,f]] && workspaceElements p == f)
        verify "bad projection" (failed (compileWeights [[1,d+1]] [gate,up] tied))
        let injected k _ _ = fmap (:[]) (T.external [1] k)
        verify "undeclared slot" (failed (compileWeights [] [gate] (injected 1)))
        verify "bad slot shape" (failed (compileWeights [] [gate] (injected 0)))
        reject "missing weight" (open "missing")
        putStrLn (show (storageType (weightLayout gate)) ++ " gate=" ++ show (weightShape gate)
            ++ " bytes=" ++ show (bytes gate) ++ " FFN plans 1/8/32 PASS")
        return (weightResource (snd (head (activeWeights p))))
    reject "escaped weight" (withStorageBytes saved (\_ _ -> return ()))

main = do
    let invalid dims block = failed (weight dims (StorageLayout () 33 1 block 34) ())
    verify "block validation" (invalid [1,33] 32 && invalid [1,33] 0)
    verify "rank validation" (invalid [1,1,33] 1)
    verify "size validation" (invalid [toInteger (maxBound :: Int),33] 1)
    args <- getArgs
    verify "expected GGUF paths" (not (null args))
    mapM_ test args
    putStrLn "M11.2 WEIGHT BINDINGS PASS"
