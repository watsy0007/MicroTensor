module GGUF.Forward (forwardSingle, forwardSequence) where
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

forwardSequence :: MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequence m tokens emit = do
    let desc = mappedDescriptor m
        tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    s <- readSpec desc
    unless (null (validateWeights desc (expectedWeights s tied))) (ioError (userError "invalid model schema"))
    unless (not (null tokens) && toInteger (length tokens) <= context s && all (\token -> token >= 0 && token < vocabulary s) tokens) (ioError (userError "invalid token"))
    let count = toInteger (length tokens)
        d = embeddingDim s; f = feedForwardDim s; k = headDim s
        q = heads s*k; v = kvHeads s*k
        open = openStorageView m
    emb <- open "token_embd.weight"
    out <- if tied then return emb else open "output.weight"
    finalNorm <- open "output_norm.weight"
    backend <- selectBackend FloatActivation
    putStrLn ("backend=" ++ backendName backend)
    withFloatBuffer d $ \x -> withFloatBuffer d $ \z -> withFloatBuffer d $ \w ->
        withFloatBuffer v $ \vb -> withFloatBuffer q $ \ab ->
        withFloatBuffer q $ \qb -> withFloatBuffer v $ \kb ->
        withFloatBuffer (blocks s*count*v) $ \kc -> withFloatBuffer (blocks s*count*v) $ \vc ->
        withFloatBuffer count $ \scores ->
        withFloatBuffer d $ \y -> withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
        withFloatBuffer (vocabulary s) $ \logits -> do
            forM_ (zip [0..] tokens) $ \(pos,token) -> do
                embeddingLookup emb token x
                emit (show pos ++ "_embedding") d x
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
                    project "attn_q" z qb
                    project "attn_k" z kb
                    project "attn_v" z vb
                    if architecture s == Qwen3 then do
                        qn <- layer "attn_q_norm"
                        kn <- layer "attn_k_norm"
                        readRowInto qn 0 w
                        headNorm k (heads s) (epsilon s) w qb
                        readRowInto kn 0 w
                        headNorm k (kvHeads s) (epsilon s) w kb
                    else return ()
                    rotate s pos (heads s) qb
                    rotate s pos (kvHeads s) kb
                    attend s count i pos qb kb vb kc vc scores ab
                    project "attn_output" ab y
                    add d y x
                    emit (show pos ++ "_attn_" ++ show i) d x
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
                    emit (show pos ++ "_layer_" ++ show i) d x
                readRowInto finalNorm 0 w
                rms d (epsilon s) w x
                emit (show pos ++ "_final_norm") d x
                floatMatVecInto backend out x logits
                emit (show pos ++ "_logits") (vocabulary s) logits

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

headNorm :: Integer -> Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
headNorm width count eps weights x = withBufferPtr weights $ \w -> withBufferPtr x $ \p ->
    forM_ [0..fromInteger count-1] $ \h -> do
        let n = fromInteger width; base = h*n
        xs <- mapM (peekElemOff p) [base..base+n-1]
        let scale = realToFrac (1 / sqrt (sum (map (\a -> let z = realToFrac a :: Double in z*z) xs) / fromInteger width + eps)) :: Float
        forM_ [0..n-1] $ \j -> do
            a <- peekElemOff p (base+j); b <- peekElemOff w j
            pokeElemOff p (base+j) (a*scale*b)

rotate :: ModelSpec -> Integer -> Integer -> FloatBuffer -> IO ()
rotate s pos nh x = withBufferPtr x $ \p ->
    forM_ [0..nh-1] $ \h -> forM_ [0..headDim s `div` 2-1] $ \j -> do
        let k = headDim s; base = h*k
            (a,b) = if architecture s == Qwen3 then (base+j,base+j+k `div` 2) else (base+2*j,base+2*j+1)
            angle = fromInteger pos / (ropeTheta s ** (fromInteger (2*j) / fromInteger k))
            c = realToFrac (cos angle); t = realToFrac (sin angle)
        u <- peekElemOff p (fromInteger a); v <- peekElemOff p (fromInteger b)
        pokeElemOff p (fromInteger a) (u*c-v*t)
        pokeElemOff p (fromInteger b) (u*t+v*c)

-- Only initialized positions 0..pos are read. Cache is scoped to this sequence.
attend :: ModelSpec -> Integer -> Integer -> Integer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> IO ()
attend s count layer pos qb kb vb kc vc scores ab =
    withBufferPtr qb $ \qp -> withBufferPtr kb $ \kp -> withBufferPtr vb $ \vp ->
    withBufferPtr kc $ \ck -> withBufferPtr vc $ \cv -> withBufferPtr scores $ \sp -> withBufferPtr ab $ \ap -> do
        let k = headDim s; width = kvHeads s*k; group = heads s `div` kvHeads s
            ix t j = fromInteger ((layer*count+t)*width+j)
        forM_ [0..width-1] $ \j -> do
            a <- peekElemOff kp (fromInteger j); b <- peekElemOff vp (fromInteger j)
            pokeElemOff ck (ix pos j) a; pokeElemOff cv (ix pos j) b
        forM_ [0..heads s-1] $ \h -> do
            let base = (h `div` group)*k
            forM_ [0..pos] $ \t -> do
                products <- mapM (\j -> do
                    a <- peekElemOff qp (fromInteger (h*k+j)); b <- peekElemOff ck (ix t (base+j))
                    return (realToFrac a * realToFrac b :: Double)) [0..k-1]
                pokeElemOff sp (fromInteger t) (realToFrac (sum products / sqrt (fromInteger k)))
            raw <- mapM (peekElemOff sp . fromInteger) [0..pos]
            let top = maximum raw; es = map (\a -> exp (realToFrac (a-top) :: Double)) raw; total = sum es
            forM_ [0..k-1] $ \j -> do
                vals <- mapM (\t -> peekElemOff cv (ix t (base+j))) [0..pos]
                pokeElemOff ap (fromInteger (h*k+j)) (realToFrac (sum (zipWith (\a b -> a*realToFrac b) es vals) / total))
