module Backend.TransformerCPU (withSession, PrecisionPolicy(..)) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView, viewLayout, storageType, rowWidth, rowCount)
import GGUF.Tensor (GGMLType(Q8_0))
import GGUF.Operations
import GGUF.Activation (floatMatVecInto, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless)
import Backend.CPU
import Model.Transformer
import Runtime.Session

import Runtime.Backend (withPrepared)

data PrecisionPolicy = StrictPrecision | LastGateUpFloat | LastDownFloat | LastFFNFloat | LastFFNOutputFloat deriving (Eq, Show)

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
                        let step pos token = do
                                embeddingLookup emb token x
                                emit (show pos ++ "_embedding") d x
                                forM_ preparedLayers $ \(i, views) -> do
                                    let normalize weight = do
                                            readRowInto weight 0 w
                                            copy d x z
                                            rms d (epsilon s) w z
                                        project name weight inp dst = do
                                            let lastLayer = i == blocks s-1
                                                gateFloat = policy == LastGateUpFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                                downFloat = policy == LastDownFloat || policy == LastFFNFloat || policy == LastFFNOutputFloat
                                                useFloat = lastLayer && ((gateFloat && (name == "ffn_gate" || name == "ffn_up")) || (downFloat && name == "ffn_down"))
                                            if useFloat then floatMatVecInto fb weight inp dst else multiply weight inp dst
                                            if lastLayer && (name == "ffn_gate" || name == "ffn_up" || name == "ffn_down") then
                                                check (show pos ++ "_" ++ name) weight inp dst
                                            else return ()
                                    normalize (attnNorm views)
                                    prepare d z
                                    project "attn_q" (attnQ views) z qb
                                    project "attn_k" (attnK views) z kb
                                    project "attn_v" (attnV views) z vb
                                    case qkNorm views of
                                      Just (qn, kn) -> do
                                        readRowInto qn 0 w
                                        headNorm k (heads s) (epsilon s) w qb
                                        readRowInto kn 0 w
                                        headNorm k (kvHeads s) (epsilon s) w kb
                                      Nothing -> return ()
                                    rotate s pos (heads s) qb
                                    rotate s pos (kvHeads s) kb
                                    attend s count i pos qb kb vb kc vc scores ab
                                    prepare q ab
                                    project "attn_output" (attnOutput views) ab y
                                    add d y x
                                    emit (show pos ++ "_attn_" ++ show i) d x
                                    let traceFF name n buf = if i == blocks s-1 then emit (show pos ++ "_ffn27_" ++ name) n buf else return ()
                                    normalize (ffnNorm views)
                                    traceFF "input" d z
                                    prepare d z
                                    project "ffn_gate" (ffnGate views) z g
                                    project "ffn_up" (ffnUp views) z u
                                    traceFF "gate" f g
                                    traceFF "up" f u
                                    gate f g u
                                    traceFF "hidden" f g
                                    prepare f g
                                    project "ffn_down" (ffnDown views) g y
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
                        withDecoderState count (vocabulary s) step action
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
