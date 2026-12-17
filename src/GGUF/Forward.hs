module GGUF.Forward (forwardSingle) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView)
import GGUF.Operations
import GGUF.Activation (floatMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless)
import Foreign.Storable (peekElemOff, pokeElemOff)

-- Position zero, one token, no cache. Softmax of a single score is one.
-- Q/K and their norms are validated separately in M4.3.3.
forwardSingle :: MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSingle m token emit = do
    let desc = mappedDescriptor m
        tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    s <- readSpec desc
    unless (null (validateWeights desc (expectedWeights s tied))) (ioError (userError "invalid model schema"))
    unless (token >= 0 && token < vocabulary s) (ioError (userError "invalid token"))
    let d = embeddingDim s; f = feedForwardDim s; k = headDim s
        q = heads s*k; v = kvHeads s*k
        open = openStorageView m
    emb <- open "token_embd.weight"
    out <- if tied then return emb else open "output.weight"
    finalNorm <- open "output_norm.weight"
    backend <- selectBackend FloatActivation
    putStrLn ("backend=" ++ backendName backend)
    withFloatBuffer d $ \x -> withFloatBuffer d $ \z -> withFloatBuffer d $ \w ->
        withFloatBuffer v $ \vb -> withFloatBuffer q $ \ab ->
        withFloatBuffer d $ \y -> withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
        withFloatBuffer (vocabulary s) $ \logits -> do
            embeddingLookup emb token x
            emit "embedding" d x
            forM_ [0..blocks s-1] $ \i -> do
                let layer name = open ("blk." ++ show i ++ "." ++ name ++ ".weight")
                    normalize name = do
                        nw <- layer name
                        readRowInto nw 0 w
                        copy d x z
                        rms d (epsilon s) w z
                    project name inp dst = do
                        weight <- layer name
                        floatMatVecInto backend weight inp dst
                normalize "attn_norm"
                project "attn_v" z vb
                -- Consecutive query heads share one KV head (GQA).
                withBufferPtr vb $ \vp -> withBufferPtr ab $ \ap ->
                    forM_ [0..fromInteger q-1] $ \j -> do
                        let h = fromInteger k; group = fromInteger (heads s `div` kvHeads s)
                            ix = ((j `div` h) `div` group)*h + j `mod` h
                        a <- peekElemOff vp ix
                        pokeElemOff ap j a
                project "attn_output" ab y
                add d y x
                emit ("attn_" ++ show i) d x
                normalize "ffn_norm"
                project "ffn_gate" z g
                project "ffn_up" z u
                withBufferPtr g $ \gp -> withBufferPtr u $ \up ->
                    forM_ [0..fromInteger f-1] $ \j -> do
                        a <- peekElemOff gp j
                        b <- peekElemOff up j
                        let e = exp (negate (abs a)); h = if a >= 0 then a/(1+e) else a*e/(1+e)
                        pokeElemOff gp j (h*b)
                project "ffn_down" g y
                add d y x
                emit ("layer_" ++ show i) d x
            readRowInto finalNorm 0 w
            rms d (epsilon s) w x
            emit "final_norm" d x
            floatMatVecInto backend out x logits
            emit "logits" (vocabulary s) logits

copy :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
copy n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q ->
    forM_ [0..fromInteger n-1] $ \i -> peekElemOff p i >>= pokeElemOff q i
add :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
add n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q ->
    forM_ [0..fromInteger n-1] $ \i -> do
        x <- peekElemOff p i; y <- peekElemOff q i; pokeElemOff q i (x+y)
rms :: Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
rms n eps w x = withBufferPtr w $ \wp -> withBufferPtr x $ \p -> do
    xs <- mapM (peekElemOff p) [0..fromInteger n-1]
    let scale = realToFrac (1 / sqrt (sum (map (\a -> let z = realToFrac a :: Double in z*z) xs) / fromInteger n + eps)) :: Float
    forM_ [0..fromInteger n-1] $ \i -> do
        a <- peekElemOff p i; b <- peekElemOff wp i; pokeElemOff p i (a*scale*b)
