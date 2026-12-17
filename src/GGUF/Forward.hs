{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Forward (forwardSingle, forwardSequence) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView)
import GGUF.Operations
import GGUF.Activation (floatMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless)
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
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
                    withBufferPtr g $ \gp -> withBufferPtr u $ \up -> fwGate (fromInteger f) gp up
                    project "ffn_down" g y
                    add d y x
                    emit (show pos ++ "_layer_" ++ show i) d x
                readRowInto finalNorm 0 w
                rms d (epsilon s) w x
                emit (show pos ++ "_final_norm") d x
                floatMatVecInto backend out x logits
                emit (show pos ++ "_logits") (vocabulary s) logits

foreign import ccall "mt_fw_copy" fwCopy :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_add" fwAdd :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_norm" fwNorm :: Int64 -> Int64 -> Double -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_gate" fwGate :: Int64 -> Ptr Float -> Ptr Float -> IO ()
foreign import ccall "mt_fw_rope" fwRope :: Int64 -> Int64 -> Int64 -> Double -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_fw_attend" fwAttend :: Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> IO ()
copy :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
copy n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q -> fwCopy (fromInteger n) p q
add :: Integer -> FloatBuffer -> FloatBuffer -> IO ()
add n a b = withBufferPtr a $ \p -> withBufferPtr b $ \q -> fwAdd (fromInteger n) p q
rms :: Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
rms n = headNorm n 1
headNorm :: Integer -> Integer -> Double -> FloatBuffer -> FloatBuffer -> IO ()
headNorm width count eps weights x = withBufferPtr weights $ \w -> withBufferPtr x $ \p -> fwNorm (fromInteger width) (fromInteger count) eps w p
rotate :: ModelSpec -> Integer -> Integer -> FloatBuffer -> IO ()
rotate s pos nh x = withBufferPtr x $ \p -> fwRope (fromInteger (headDim s)) (fromInteger nh) (fromInteger pos) (ropeTheta s) (if architecture s == Qwen3 then 1 else 0) p
attend :: ModelSpec -> Integer -> Integer -> Integer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> FloatBuffer -> IO ()
attend s count layer pos qb kb vb kc vc scores ab =
    withBufferPtr qb $ \qp -> withBufferPtr kb $ \kp -> withBufferPtr vb $ \vp ->
    withBufferPtr kc $ \ck -> withBufferPtr vc $ \cv -> withBufferPtr scores $ \sp -> withBufferPtr ab $ \ap ->
        fwAttend (fromInteger (headDim s)) (fromInteger (heads s)) (fromInteger (kvHeads s)) (fromInteger count) (fromInteger layer) (fromInteger pos) qp kp vp ck cv sp ap
