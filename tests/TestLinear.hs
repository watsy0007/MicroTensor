module TestLinear where

import Backend.ProjectionCPU (runLinear, runPrefix)
import Compiler.Weights
import Control.Exception (try, IOException)
import Control.Monad (forM_, unless)
import Foreign.Marshal.Array (peekArray, pokeArray)
import GGUF.Mapped (withMappedModel)
import GGUF.MatVec (matVecInto)
import GGUF.Operations
import GGUF.Storage (storageType)
import GGUF.Weight
import System.Environment (getArgs)
import qualified Tensor as T

check msg ok = unless ok (ioError (userError msg))
reject msg action = do
    r <- try action :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> ioError (userError msg)

readFloats n b = withBufferPtr b (peekArray n)
writeFloats b xs = withBufferPtr b (\p -> pokeArray p xs)
asDouble :: Float -> Double
asDouble = realToFrac

test path = do
    escaped <- withMappedModel path $ \model -> do
        gate <- openWeight model "blk.0.ffn_gate.weight"
        down <- openWeight model "blk.0.ffn_down.weight"
        forM_ [gate,down] $ \w -> do
            let [n,k] = weightShape w
                view = weightResource w
                extra [x] [a] = do
                    y <- T.linearProjection a x
                    z <- T.neg y
                    return [z]
            case compileWeights [[1,k]] [w] extra >>= lowerLinear of
                Left _ -> return ()
                Right _ -> error "accepted extra computation"
            forM_ [1,2,5,8,32] $ \m -> do
                plan <- either error return (compileLinear m w)
                check "dimensions" (linearDimensions plan == (m,k,n))
                withFloatRows (toInteger m) (toInteger k) $ \x rows ->
                    withFloatRows (toInteger m) (toInteger n) $ \y outs ->
                    withFloatBuffer (toInteger n) $ \ref ->
                    withFloatBuffer (toInteger k) $ \scratch -> do
                        let values i = [fromIntegral ((j*31+i*7) `mod` 97-48)/53 | j <- [0..k-1]]
                            run = runLinear plan x y
                        reject "alias" (runLinear plan x x)
                        reject "row overflow" (runPrefix plan (toInteger m+1) x y)
                        withFloatBuffer 1 $ \small -> do
                            reject "short input" (runLinear plan small y)
                            reject "short output" (runLinear plan x small)
                        forM_ [0,11] $ \seed -> do
                            forM_ (zip [seed..] rows) $ \(i,r) -> writeFloats r (values i)
                            run
                            forM_ (zip rows outs) $ \(r,out) -> do
                                matVecInto view r ref
                                a <- readFloats n ref
                                b <- readFloats n out
                                let sq v = v*v
                                    err = sum (zipWith (\u v -> sq (asDouble u-asDouble v)) a b)
                                    norm = sum (map (sq . asDouble) a)
                                check "row relative L2" (err <= 4e-10 * max 1e-24 norm)
                            -- Decode a sampled row independently and accumulate in Double.
                            readRowInto view (toInteger (n-1)) scratch
                            ws <- readFloats k scratch
                            ys <- readFloats n (last outs)
                            let terms = zipWith (\u v -> asDouble u * asDouble v) ws (values (seed+m-1))
                            check "reference dot" (abs (asDouble (last ys) - sum terms)
                                <= 2e-5 * max 1 (sum (map abs terms)))
            putStrLn (show (storageType (weightLayout w)) ++ " " ++ show [n,k] ++ " linear 1/2/5/8/32 PASS")
        either error return (compileLinear 1 gate)
    let (_,k,n) = linearDimensions escaped
    withFloatBuffer (toInteger k) $ \x -> withFloatBuffer (toInteger n) $ \y ->
        reject "closed mapping" (runLinear escaped x y)

main = do
    paths <- getArgs
    check "expected GGUF paths" (not (null paths))
    mapM_ test paths
    putStrLn "M11.3 LINEAR PASS"
