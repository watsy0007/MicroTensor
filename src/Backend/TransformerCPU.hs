{-# LANGUAGE ForeignFunctionInterface #-}
-- | CPU transformer session and prefill scheduling.
module Backend.TransformerCPU (withSession, withSessionKernels, PrecisionPolicy(..)) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, viewLayout, storageType, rowWidth, rowCount, withStorageBytes)
import GGUF.Weight (openWeightView, planProjection)
import qualified Backend.ProjectionCPU as Linear
import GGUF.Tensor (GGMLType(Q8_0,F32))
import GGUF.Operations
import GGUF.Activation (floatMatVecInto, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless, when)
import System.Environment (lookupEnv)
import Backend.CPU
import Model.Transformer
import Model.FFNExpression (FFNOps(..), expressFFN)
import Model.AttentionPlan (prepareAttentionPlan, runAttentionPlan)
import Data.Int (Int64)
import Data.IORef
import Foreign.Ptr (Ptr)
import Data.Word (Word8)
import Foreign.C.Types (CInt)
import System.IO (hPutStrLn, stderr)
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
        open = openWeightView m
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
                        (profiled, snapshot, timeProjection) <- profileOps ops
                        step <- prepareTransformerStepSelective s preparedLayers emb finalNorm out profiled buffers
                        batchMode <- lookupEnv "MT_CPU_PREFILL"
                        case maybe "layer" id batchMode of
                            "token" -> withBatchDecoderState count (vocabulary s) (step True) (selectiveBatch step) snapshot action
                            "layer" -> do
                                phases <- prepareTransformerPhases s preparedLayers emb finalNorm out profiled buffers
                                flag <- lookupEnv "MT_CPU_FFN_BATCH"
                                unless (flag `elem` [Nothing,Just "off",Just "gemv",Just "gemm",Just "compiled"])
                                    (ioError (userError "invalid MT_CPU_FFN_BATCH"))
                                when (flag == Just "compiled" && (mode /= FloatActivation || probe))
                                    (ioError (userError "compiled FFN requires float activations"))
                                let width = min 32 count
                                    dense (_,l) = all (\a -> storageType (viewLayout a) == F32)
                                        [ffnGate l,ffnUp l,ffnDown l]
                                    enabled = mode == FloatActivation && not probe && width >= 4
                                        && (flag == Just "compiled" || (all dense preparedLayers && flag `elem` [Just "gemv",Just "gemm"]))
                                    session batch = withBatchDecoderState count (vocabulary s) (step True) batch snapshot action
                                if enabled then
                                    withDenseFFN timeProjection s preparedLayers profiled buffers width flag phases session
                                else withHiddenBuffers d width $ \slots -> session (layerBatch d x slots phases)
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

foreign import ccall "mt_ffn_f32" projectF32 ::
    CInt -> Ptr Float -> Ptr Word8 -> Ptr Float -> Int64 -> Int64 -> Int64 -> IO CInt

-- LastLogits only. The original layer schedule handles short tails and AllLogits.
withDenseFFN timeProjection s layers ops buffers@(TransformerBuffers x _ w _ _ _ _ _ _ _ _)
             width flag phases@(embed,_,finish) session =
    withFloatRows width d $ \hidden slots ->
    withFloatBuffer (width*d) $ \normalized ->
    withFloatBuffer (width*f) $ \gates ->
    withFloatBuffer (width*f) $ \ups ->
    withFloatBuffer (width*d) $ \down -> do
        plans <- mapM bind layers
        reported <- newIORef False
        let fallback = layerBatch d x slots phases
            batch AllLogits pos ts = fallback AllLogits pos ts
            batch LastLogits pos ts = go pos ts
            go _ [] = return ()
            go pos ts = do
                let (chunk,rest) = splitAt (length slots) ts
                    m = toInteger (length chunk)
                    rows = zip3 [pos..] chunk slots
                if m < 4 then fallback LastLogits pos ts else do
                    forM_ rows $ \(p,t,h) -> embed p t >> copy d x h
                    let norm weight input = do
                            opReadWeight ops weight w
                            opCopy ops (m*d) input normalized
                            opHeadNorm ops d m (epsilon s) w normalized
                            return normalized
                        activate a b = opGate ops (m*f) a b >> return a
                        residual a b = opAdd ops (m*d) b a >> return a
                        algebra = FFNOps norm (project m) activate residual
                    forM_ plans $ \(normW,gateP,upP,downP,plan) -> do
                        forM_ rows $ \(p,_,h) -> copy d h x >> runAttentionPlan plan p >> copy d x h
                        _ <- expressFFN algebra normW (gateP,gates) (upP,ups) (downP,down) hidden
                        return ()
                    seen <- readIORef reported
                    unless seen $ do
                        hPutStrLn stderr ("cpu_ffn_batch=" ++ maybe "off" id flag)
                        writeIORef reported True
                    if null rest then do
                        let (p,_,h) = last rows
                        copy d h x
                        finish p
                    else go (pos+m) rest
        session batch
  where
    d = embeddingDim s
    f = feedForwardDim s
    bind (i,l) = case prepareAttentionPlan s i l ops buffers of
        Left err -> ioError (userError err)
        Right plan -> do
            -- Bind code and weight once, outside the per-chunk loop.
            g <- prepare "ffn_gate" (ffnGate l)
            u <- prepare "ffn_up" (ffnUp l)
            o <- prepare "ffn_down" (ffnDown l)
            return (ffnNorm l,g,u,o,plan)
    prepare name weight = do
        run <- if flag == Just "compiled" then
            case planProjection width weight of
                Left err -> ioError (userError err)
                Right p -> return (Linear.runPrefix p)
            else return (dense weight)
        return (name,run)
    project m ((name,run),dst) input = do
        timeProjection name (run m input dst)
        return dst
    dense weight m input dst = do
        let layout = viewLayout weight
            k = rowWidth layout
            n = rowCount layout
        withStorageBytes weight $ \bytes wp ->
            withBufferPtr input $ \xp -> withBufferPtr dst $ \yp -> do
                unless (bytes == 4*n*k && m*k <= bufferCapacity input && m*n <= bufferCapacity dst)
                    (ioError (userError "invalid dense FFN projection"))
                rc <- projectF32 (if flag == Just "gemm" then 1 else 0) xp wp yp
                    (fromInteger m) (fromInteger k) (fromInteger n)
                unless (rc == 0) (ioError (userError "dense FFN projection failed"))
