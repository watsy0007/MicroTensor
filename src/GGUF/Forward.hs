{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Forward (forwardSingle, forwardSequence, forwardSequenceMode, forwardSequenceExperiment, PrecisionPolicy(..), DecoderSession, withDecoderSession, withDecoderSessionLogged, prefill, decodeToken, decoderPosition, decoderCapacity, resetDecoder) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView, viewLayout, storageType, rowWidth, rowCount)
import GGUF.Tensor (GGMLType(Q8_0))
import GGUF.Operations
import GGUF.Activation (floatMatVecInto, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto)
import GGUF.Backend
import Control.Exception (bracket)
import Data.IORef
import Control.Monad (forM, forM_, unless)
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
forwardSequence = forwardSequenceMode FloatActivation

forwardSequenceMode :: ComputeMode -> MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequenceMode mode = forwardSequenceExperiment mode StrictPrecision False

data PrecisionPolicy = StrictPrecision | LastGateUpFloat | LastDownFloat | LastFFNFloat | LastFFNOutputFloat deriving (Eq, Show)

forwardSequenceExperiment :: ComputeMode -> PrecisionPolicy -> Bool -> MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequenceExperiment mode policy probe m tokens emit =
    withSession putStrLn mode policy probe m (toInteger (length tokens)) emit $ \session -> do
        prefill session tokens

-- Single-threaded scoped session. Trace buffers are borrowed, not snapshots.
-- Nothing means busy, failed, or closed; only successful steps commit position.
data DecoderSession = DecoderSession Integer Integer (IORef (Maybe Integer)) (Integer -> Integer -> IO ())

decoderCapacity :: DecoderSession -> Integer
decoderCapacity (DecoderSession cap _ _ _) = cap

decoderPosition :: DecoderSession -> IO Integer
decoderPosition (DecoderSession _ _ state _) = do
    p <- readIORef state
    case p of
        Just n -> return n
        Nothing -> ioError (userError "decoder unavailable")

resetDecoder :: DecoderSession -> IO ()
resetDecoder session@(DecoderSession _ _ state _) = do
    _ <- decoderPosition session
    writeIORef state (Just 0)

decodeToken :: DecoderSession -> Integer -> IO ()
decodeToken session@(DecoderSession cap vocab state step) token = do
    pos <- decoderPosition session
    unless (token >= 0 && token < vocab) (ioError (userError "invalid token"))
    unless (pos < cap) (ioError (userError "decoder capacity exceeded"))
    writeIORef state Nothing
    step pos token
    writeIORef state (Just (pos+1))

-- Validate the entire batch before touching the KV cache.
prefill :: DecoderSession -> [Integer] -> IO ()
prefill session@(DecoderSession cap vocab _ _) tokens = do
    pos <- decoderPosition session
    unless (all (\token -> token >= 0 && token < vocab) tokens)
        (ioError (userError "invalid token"))
    unless (toInteger (length tokens) <= cap - pos)
        (ioError (userError "decoder capacity exceeded"))
    forM_ tokens (decodeToken session)

withDecoderSession :: ComputeMode -> MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withDecoderSession = withDecoderSessionLogged putStrLn

withDecoderSessionLogged
    :: (String -> IO ())
    -> ComputeMode
    -> MappedModel
    -> Integer
    -> (String -> Integer -> FloatBuffer -> IO ())
    -> (DecoderSession -> IO a)
    -> IO a
withDecoderSessionLogged logger mode =
    withSession logger mode StrictPrecision False

withSession :: (String -> IO ()) -> ComputeMode -> PrecisionPolicy -> Bool -> MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withSession logger mode policy probe m count emit action = do
    let desc = mappedDescriptor m
        tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    s <- readSpec desc
    unless (null (validateWeights desc (expectedWeights s tied))) (ioError (userError "invalid model schema"))
    unless (count > 0 && count <= context s) (ioError (userError "invalid decoder capacity"))
    let d = embeddingDim s; f = feedForwardDim s; k = headDim s
        q = heads s*k; v = kvHeads s*k
        open = openStorageView m
    emb <- open "token_embd.weight"
    out <- if tied then return emb else open "output.weight"
    finalNorm <- open "output_norm.weight"
    backend <- selectBackend mode
    logger ("backend=" ++ backendName backend)
    fb <- selectBackend FloatActivation
    unless (mode == Int8Activation || policy == StrictPrecision) (ioError (userError "ablation requires INT8"))
    unless (not probe || (mode == FloatActivation && backendMode backend == FloatActivation)) (ioError (userError "probe requires FP32"))
    let layerNames =
            [ "attn_norm"
            , "attn_q"
            , "attn_k"
            , "attn_v"
            , "attn_output"
            , "ffn_norm"
            , "ffn_gate"
            , "ffn_up"
            , "ffn_down"
            ] ++
            (if architecture s == Qwen3
                then ["attn_q_norm", "attn_k_norm"]
                else [])

    preparedLayers <- forM [0..blocks s-1] $ \i -> do
        views <- forM layerNames $ \name -> do
            weight <- open
                ("blk." ++ show i ++ "." ++ name ++ ".weight")
            return (name, weight)
        return (i, views)

    let run prepare multiply check =
            withFloatBuffer d $ \x -> withFloatBuffer d $ \z -> withFloatBuffer d $ \w ->
                withFloatBuffer v $ \vb -> withFloatBuffer q $ \ab ->
                withFloatBuffer q $ \qb -> withFloatBuffer v $ \kb ->
                withFloatBuffer (blocks s*count*v) $ \kc -> withFloatBuffer (blocks s*count*v) $ \vc ->
                withFloatBuffer count $ \scores ->
                withFloatBuffer d $ \y -> withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
                withFloatBuffer (vocabulary s) $ \logits -> do
                    let step pos token = do
                            embeddingLookup emb token x
                            emit (show pos ++ "_embedding") d x
                            forM_ preparedLayers $ \(i, views) -> do
                                let layer name =
                                        case lookup name views of
                                            Just weight -> return weight
                                            Nothing -> ioError
                                                (userError ("missing prepared weight: " ++ name))
                                    normalize name = do
                                        nw <- layer name
                                        readRowInto nw 0 w
                                        copy d x z
                                        rms d (epsilon s) w z
                                    project name inp dst = do
                                        weight <- layer name
                                        let lastLayer = i == blocks s-1
                                            gateFloat = policy == LastGateUpFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                            downFloat = policy == LastDownFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                            useFloat = lastLayer && ((gateFloat && (name == "ffn_gate" || name == "ffn_up")) || (downFloat && name == "ffn_down"))
                                        if useFloat then floatMatVecInto fb weight inp dst else multiply weight inp dst
                                        if lastLayer && (name == "ffn_gate" || name == "ffn_up" || name == "ffn_down") then
                                            check (show pos ++ "_" ++ name) weight inp dst
                                        else return ()
                                normalize "attn_norm"
                                prepare d z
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
                                prepare q ab
                                project "attn_output" ab y
                                add d y x
                                emit (show pos ++ "_attn_" ++ show i) d x
                                let traceFF name n buf = if i == blocks s-1 then emit (show pos ++ "_ffn27_" ++ name) n buf else return ()
                                normalize "ffn_norm"
                                traceFF "input" d z
                                prepare d z
                                project "ffn_gate" z g
                                project "ffn_up" z u
                                traceFF "gate" f g
                                traceFF "up" f u
                                withBufferPtr g $ \gp -> withBufferPtr u $ \up -> fwGate (fromInteger f) gp up
                                traceFF "hidden" f g
                                prepare f g
                                project "ffn_down" g y
                                traceFF "down" d y
                                add d y x
                                emit (show pos ++ "_layer_" ++ show i) d x
                            readRowInto finalNorm 0 w
                            rms d (epsilon s) w x
                            emit (show pos ++ "_final_norm") d x
                            prepare d x
                            if policy == LastFFNOutputFloat then floatMatVecInto fb out x logits else multiply out x logits
                            check (show pos ++ "_output") out x logits
                            emit (show pos ++ "_logits") (vocabulary s) logits
                    bracket (newIORef (Just 0)) (\state -> writeIORef state Nothing) $ \state ->
                        action (DecoderSession count (vocabulary s) state step)
    case mode of
        FloatActivation -> if probe then do
            ib <- selectBackend Int8Activation
            unless (backendCode ib == 5) (ioError (userError "SDOT backend required for probe"))
            withActivationWorkspaceMode Int8Activation (maximum [d,f,q]) $ \ws ->
                run (\_ _ -> return ()) (floatMatVecInto backend) (\name weight inp dst -> do
                    let l = viewLayout weight; n = rowWidth l; rows = rowCount l
                    emit (name ++ "_float") rows dst
                    quantizeInto n inp ws
                    withFloatBuffer rows $ \tmp -> do
                        quantizedMatVecInto scalarIntBackend weight ws tmp
                        emit (name ++ "_scalar") rows tmp
                        quantizedMatVecInto ib weight ws tmp
                        emit (name ++ "_sdot") rows tmp)
            else run (\_ _ -> return ()) (floatMatVecInto backend) (\_ _ _ _ -> return ())
        _ -> do
            -- Strict mode: reject mixed/F32 matrix storage, never silently fallback.
            let matrices = [name | WeightSpec name dims _ <- expectedWeights s tied, length dims == 2]
            forM_ matrices $ \name -> do
                weight <- open name
                unless (storageType (viewLayout weight) == Q8_0) (ioError (userError "INT8 requires Q8_0 matrices"))
            withActivationWorkspaceMode mode (maximum [d,f,q]) $ \ws ->
                run (\n x -> quantizeInto n x ws) (\weight _ dst -> quantizedMatVecInto backend weight ws dst) (\_ _ _ _ -> return ())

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
