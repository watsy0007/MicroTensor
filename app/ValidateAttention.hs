module ValidateAttention where
import GGUF.Architecture (readSpec, embeddingDim, headDim, heads, kvHeads, epsilon, architecture, Architecture(..))
import GGUF.Mapped (withMappedModel, mappedDescriptor)
import GGUF.Storage
import GGUF.Operations
import GGUF.Activation
import GGUF.Backend
import Control.Monad (forM_, unless)
import Foreign.Storable (peekElemOff, pokeElemOff)
import System.Environment (getArgs)

values :: Integer -> FloatBuffer -> IO [Float]
values n b = withBufferPtr b $ \p -> mapM (peekElemOff p) [0..fromInteger n-1]

emit :: String -> Integer -> FloatBuffer -> IO ()
emit name n b = do
    xs <- values n b
    unless (all (\x -> not (isNaN x || isInfinite x)) xs) (ioError (userError "nonfinite output"))
    putStrLn (name ++ "=" ++ show xs)

-- Reference-stage normalization, not the future hot-path implementation.
norm :: Integer -> Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
norm width count eps weights x = withBufferPtr weights $ \w -> withBufferPtr x $ \p ->
    forM_ [0..fromInteger count-1] $ \h -> do
        let n = fromInteger width; base = h*n
        xs <- mapM (peekElemOff p) [base..base+n-1]
        let scale = realToFrac (1 / sqrt (sum (map (\a -> let z = realToFrac a :: Double in z*z) xs) / fromInteger width + eps)) :: Float
        forM_ [0..n-1] $ \i -> do
            a <- peekElemOff p (base+i)
            b <- peekElemOff w i
            pokeElemOff p (base+i) (a*scale*b)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path $ \m -> do
            s <- readSpec (mappedDescriptor m)
            let d = embeddingDim s; k = headDim s; q = heads s*k; v = kvHeads s*k
                open name = openStorageView m ("blk.0." ++ name ++ ".weight")
            emb <- openStorageView m "token_embd.weight"
            an <- open "attn_norm"
            qw <- open "attn_q"
            kw <- open "attn_k"
            vw <- open "attn_v"
            backend <- selectBackend FloatActivation
            putStrLn ("backend=" ++ backendName backend)
            withFloatBuffer d $ \x -> withFloatBuffer d $ \w ->
                withFloatBuffer q $ \qb -> withFloatBuffer v $ \kb -> withFloatBuffer v $ \vb -> do
                    embeddingLookup emb 0 x
                    readRowInto an 0 w
                    norm d 1 (epsilon s) w x
                    emit "input" d x
                    floatMatVecInto backend qw x qb
                    floatMatVecInto backend kw x kb
                    floatMatVecInto backend vw x vb
                    emit "q" q qb
                    emit "k" v kb
                    emit "v" v vb
                    if architecture s == Qwen3 then do
                        qn <- open "attn_q_norm"
                        kn <- open "attn_k_norm"
                        readRowInto qn 0 w
                        norm k (heads s) (epsilon s) w qb
                        readRowInto kn 0 w
                        norm k (kvHeads s) (epsilon s) w kb
                        emit "q_norm" q qb
                        emit "k_norm" v kb
                    else return ()
        _ -> ioError (userError "usage: validate-attention MODEL.gguf")
