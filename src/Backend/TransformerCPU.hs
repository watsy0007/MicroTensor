module Backend.TransformerCPU (withSession, withSessionKernels, PrecisionPolicy(..)) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView, viewLayout, storageType, rowWidth, rowCount)
import GGUF.Tensor (GGMLType(Q8_0))
import GGUF.Operations
import GGUF.Activation (floatMatVecInto, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless, when)
import System.Environment (lookupEnv)
import Backend.CPU
import Model.Transformer
import Runtime.Session
import Runtime.Profiling (profileOps)

import Runtime.Backend (withPrepared)

data PrecisionPolicy = StrictPrecision | LastGateUpFloat | LastDownFloat | LastFFNFloat | LastFFNOutputFloat deriving (Eq, Show)

withSession :: (String -> IO ()) -> ComputeMode -> PrecisionPolicy -> Bool -> MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withSession = withSessionKernels (\_ -> return (add,rms,headNorm,gate))

withSessionKernels select logger mode policy probe m count emit action = do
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
    (addK,rmsK,headK,gateK) <- select s
    let plan = transformerPlan s tied
    withPrepared prepareLayers plan open $ \preparedLayers -> do
        let run prepare multiply check =
                withFloatBuffer d $ \x -> withFloatBuffer d $ \z -> withFloatBuffer d $ \w ->
                    withFloatBuffer v $ \vb -> withFloatBuffer q $ \ab ->
                    withFloatBuffer q $ \qb -> withFloatBuffer v $ \kb ->
                    withFloatBuffer (blocks s*count*v) $ \kc -> withFloatBuffer (blocks s*count*v) $ \vc ->
                    withFloatBuffer count $ \scores ->
                    withFloatBuffer d $ \y -> withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
                    withFloatBuffer (vocabulary s) $ \logits -> do
                        let project i pos name weight inp dst = do
                                let lastLayer = i == blocks s-1
                                    gateFloat = policy == LastGateUpFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                    downFloat = policy == LastDownFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                    useFloat = lastLayer && ((gateFloat && (name == "ffn_gate" || name == "ffn_up")) || (downFloat && name == "ffn_down"))
                                if useFloat then floatMatVecInto fb weight inp dst else multiply weight inp dst
                                if lastLayer && (name == "ffn_gate" || name == "ffn_up" || name == "ffn_down") then
                                    check (show pos ++ "_" ++ name) weight inp dst
                                else return ()
                            output pos weight inp dst = do
                                if policy == LastFFNOutputFloat then floatMatVecInto fb weight inp dst else multiply weight inp dst
                                check (show pos ++ "_output") weight inp dst
                            ops = TransformerOps embeddingLookup (\weight -> readRowInto weight 0)
                                copy addK rmsK headK rotate
                                (\i pos qbuf kbuf vbuf dst -> attend s count i pos qbuf kbuf vbuf kc vc scores dst)
                                gateK prepare project output emit
                            buffers = TransformerBuffers x z w vb ab qb kb y g u logits
                        (profiled, snapshot) <- profileOps ops
                        step <- prepareTransformerStepSelective s preparedLayers emb finalNorm out profiled buffers
                        batchMode <- lookupEnv "MT_CPU_PREFILL"
                        case batchMode of
                            Nothing -> withBatchDecoderState count (vocabulary s) (step True) (selectiveBatch step) snapshot action
                            Just "token" -> withBatchDecoderState count (vocabulary s) (step True) (selectiveBatch step) snapshot action
                            Just "layer" -> do
                                phases <- prepareTransformerPhases s preparedLayers emb finalNorm out profiled buffers
                                withHiddenBuffers d (min 32 count) $ \slots ->
                                    withBatchDecoderState count (vocabulary s) (step True)
                                        (layerBatch d x slots phases) snapshot action
                            _ -> ioError (userError "invalid MT_CPU_PREFILL")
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


prepareLayers :: TransformerPlan -> (String -> IO w) -> ([(Integer, LayerWeights w)] -> IO a) -> IO a
prepareLayers plan resolve action = mapM (prepareLayer resolve) (planLayers plan) >>= action

-- Scoped persistent hidden states; all other workspace remains single-token.
withHiddenBuffers :: Integer -> Integer -> ([FloatBuffer] -> IO a) -> IO a
withHiddenBuffers d n action
    | n <= 0 = action []
    | otherwise = withFloatBuffer d $ \buf ->
        withHiddenBuffers d (n-1) (action . (buf:))

layerBatch d x slots (embed, layers, finish) mode = go
  where
    go _ [] = return ()
    go pos tokens = do
        let (chunk, rest) = splitAt (length slots) tokens
            rows = zip3 [pos..] chunk slots
        forM_ rows $ \(p,t,h) -> embed p t >> copy d x h
        forM_ layers $ \layer ->
            forM_ rows $ \(p,_,h) -> copy d h x >> layer p >> copy d x h
        let next = pos + toInteger (length chunk)
        forM_ rows $ \(p,_,h) ->
            when (mode == AllLogits || (null rest && p == next-1)) (copy d h x >> finish p)
        go next rest
