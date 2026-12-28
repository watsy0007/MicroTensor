module Model.Transformer
    ( LayerWeights(..), TransformerOps(..), TransformerBuffers(..)
    , TransformerPlan(..), transformerPlan, sessionPlan, prepareLayer, prepareLayers, withTransformerBuffers
    , transformerStep, prepareTransformerStep, prepareTransformerStepSelective
    , prepareTransformerPhases, prepareTransformerSchedule, prepareEndpoints, runPhases
    ) where
import qualified Compiler.Transformer as C
import Model.TransformerTypes
import Model.FFNPlan
import Model.AttentionExpression
import Model.AttentionPlan
import Model.LayerPlan
import System.Environment (lookupEnv)
import GGUF.Architecture (ModelSpec(..), Architecture(..), readSpec, expectedWeights, validateWeights)
import GGUF.Model (ModelDescriptor, lookupTensor)
import Control.Monad (forM_, when, unless)

type Phases = (Integer -> Integer -> IO (), [Integer -> IO ()], Integer -> IO ())
type Schedule b = (Integer -> Integer -> b -> IO (), Phases)
type BoundLayer w b = (Integer, LayerWeights w, Maybe (FFNPlan b), Maybe (AttentionPlan b), Maybe (LayerPlan b))

data TransformerPlan = TransformerPlan
    { planSpec :: ModelSpec, planTied :: Bool
    , planLayers :: [(Integer, LayerWeights String)]
    }
transformerPlan :: ModelSpec -> Bool -> TransformerPlan
transformerPlan s tied = TransformerPlan s tied [(i, layer i) | i <- [0..blocks s-1]]
  where
    layer i = let w name = "blk." ++ show i ++ "." ++ name ++ ".weight" in
        LayerWeights (w "attn_norm") (w "attn_q") (w "attn_k") (w "attn_v")
            (w "attn_output") (w "ffn_norm") (w "ffn_gate") (w "ffn_up") (w "ffn_down")
            (if architecture s == Qwen3 then Just (w "attn_q_norm", w "attn_k_norm") else Nothing)

-- Validate the file geometry before specializing the plan to a session.
sessionPlan :: ModelDescriptor -> Integer -> IO TransformerPlan
sessionPlan desc cap = do
    spec <- readSpec desc
    let tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    unless (cap > 0 && cap <= context spec) (ioError (userError "invalid decoder capacity"))
    case validateWeights desc (expectedWeights spec tied) of
        err:_ -> ioError (userError ("invalid model schema: " ++ err))
        [] -> return (transformerPlan (spec {context = cap}) tied)

prepareLayers :: TransformerPlan -> (String -> IO w) -> ([(Integer, LayerWeights w)] -> IO a) -> IO a
prepareLayers plan resolve use = mapM (prepareLayer resolve) (planLayers plan) >>= use

-- Only transient single-token roles are shared. KV, scores and staging are
-- backend-owned. W holds both embedding-wide and per-head norm weights.
withTransformerBuffers :: ModelSpec -> (Integer -> (b -> IO a) -> IO a)
    -> (TransformerBuffers b -> IO a) -> IO a
withTransformerBuffers s alloc use =
    alloc d $ \x -> alloc d $ \z -> alloc (max d k) $ \w ->
    alloc v $ \vb -> alloc q $ \ab -> alloc q $ \qb -> alloc v $ \kb ->
    alloc d $ \y -> alloc f $ \g -> alloc f $ \u -> alloc (vocabulary s) $ \logits ->
    use (TransformerBuffers x z w vb ab qb kb y g u logits)
  where
    d = embeddingDim s
    f = feedForwardDim s
    k = headDim s
    q = heads s*k
    v = kvHeads s*k

-- Resolve tied weights exactly once, including for copied Metal resources.
prepareEndpoints :: TransformerPlan -> (String -> IO w) -> IO (w,w,w)
prepareEndpoints plan resolve = do
    emb <- resolve "token_embd.weight"
    out <- if planTied plan then return emb else resolve "output.weight"
    norm <- resolve "output_norm.weight"
    return (emb,norm,out)

prepareLayer :: (String -> IO w) -> (Integer, LayerWeights String) -> IO (Integer, LayerWeights w)
prepareLayer resolve (i,l) = do
    a <- resolve (attnNorm l)
    q <- resolve (attnQ l)
    k <- resolve (attnK l)
    v <- resolve (attnV l)
    o <- resolve (attnOutput l)
    n <- resolve (ffnNorm l)
    g <- resolve (ffnGate l)
    u <- resolve (ffnUp l)
    d <- resolve (ffnDown l)
    norms <- case qkNorm l of
        Nothing -> return Nothing
        Just (qn,kn) -> do
            x <- resolve qn
            y <- resolve kn
            return (Just (x,y))
    return (i, LayerWeights a q k v o n g u d norms)

transformerStep :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> Integer -> Integer -> IO ()
transformerStep s layers emb finalNorm out ops buffers =
    transformerStepWith s [(i, views, Nothing, Nothing, Nothing) | (i, views) <- layers]
        emb finalNorm out ops buffers True

-- Bind once, after workspace allocation and backend selection.
prepareTransformerStep :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> IO (Integer -> Integer -> IO ())
prepareTransformerStep s layers emb finalNorm out ops buffers = do
    step <- prepareTransformerStepSelective s layers emb finalNorm out ops buffers
    return (step True)

prepareTransformerStepSelective :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> IO (Bool -> Integer -> Integer -> IO ())
prepareTransformerStepSelective s layers emb finalNorm out ops buffers = do
    phases <- prepareTransformerPhases s layers emb finalNorm out ops buffers
    return (runPhases phases)

prepareTransformerPhases :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b
    -> IO Phases
prepareTransformerPhases s layers emb finalNorm out ops buffers = do
    (_,phases) <- prepareTransformerSchedule s layers emb finalNorm out ops buffers
    return phases

-- The explicit destination lets Metal stage a full batch without copying via X.
prepareTransformerSchedule :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b
    -> IO (Schedule b)
prepareTransformerSchedule s layers emb finalNorm out ops buffers = do
    mode <- lookupEnv "MT_FFN_PLAN"
    attentionMode <- lookupEnv "MT_ATTENTION_PLAN"
    layerMode <- lookupEnv "MT_LAYER_PLAN"
    let valid m = m == Nothing || m == Just "legacy" || m == Just "planned"
    if valid mode && valid attentionMode && (layerMode == Nothing || layerMode == Just "split" || layerMode == Just "unified") then return () else ioError (userError "invalid plan mode")
    case C.compile s layers of
        Left err -> ioError (userError err)
        Right (C.Template width scheduled tailOps) ->
            case mapM (bind mode attentionMode layerMode) scheduled of
                Left err -> ioError (userError err)
                Right bound -> return (transformerPhases s width tailOps bound emb finalNorm out ops buffers)
  where
    prepareUnified = prepareLayerPlan s
    prepareSplit = prepareFFN s
    prepareAttention = prepareAttentionPlan s
    bind mode attentionMode layerMode (i, views)
      | mode /= Just "legacy" && attentionMode /= Just "legacy" && layerMode /= Just "split" = do
        plan <- prepareUnified i views ops buffers
        return (i, views, Nothing, Nothing, Just plan)
      | otherwise = do
        ffn <- if mode == Just "legacy" then return Nothing else fmap Just (prepareSplit i views ops buffers)
        attn <- if attentionMode == Just "legacy" then return Nothing else fmap Just (prepareAttention i views ops buffers)
        return (i, views, ffn, attn, Nothing)

transformerStepWith :: ModelSpec -> [BoundLayer w b] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> Bool -> Integer -> Integer -> IO ()
transformerStepWith s layers emb finalNorm out ops buffers =
    let d = embeddingDim s
        tailOps = [C.FinalNorm d (epsilon s), C.LMHead d (vocabulary s)]
    in runPhases (snd (transformerPhases s d tailOps layers emb finalNorm out ops buffers))

runPhases :: Phases -> Bool -> Integer -> Integer -> IO ()
runPhases (embed, layers, finish) wantLogits pos token = do
    embed pos token
    forM_ layers ($ pos)
    when wantLogits (finish pos)

transformerPhases :: ModelSpec -> Integer -> [C.Finish] -> [BoundLayer w b] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> Schedule b
transformerPhases s width tailOps layers emb finalNorm out ops (TransformerBuffers x z w vb ab qb kb y g u logits) =
    (embedAt, (embed, map layer layers, finish))
  where
    d = embeddingDim s; f = feedForwardDim s; k = headDim s; q = heads s*k
    emit = opEmit ops
    prepare = opPrepare ops
    normalize weight = do
        opReadWeight ops weight w
        opCopy ops d x z
        opRms ops d (epsilon s) w z
    embed pos token = embedAt pos token x
    embedAt pos token dst = do
        opEmbedding ops emb token dst
        emit (show pos ++ "_embedding") width dst
    layer (i, views, ffnPlan, attnPlan, layerPlan) pos = do
        let project = opProject ops i pos
            traceFF name n buf = if i == blocks s-1 then emit (show pos ++ "_ffn27_" ++ name) n buf else return ()
        case layerPlan of
          Just plan -> runLayerPlan plan pos traceFF
          Nothing -> do
            let normalizeA weight input = do
                    opReadWeight ops weight w
                    opCopy ops d input z
                    opRms ops d (epsilon s) w z
                    return z
                projectA name weight input = do
                    dst <- case name of
                        Query -> return qb
                        Key -> return kb
                        Value -> return vb
                        Output -> return y
                    case name of
                        Query -> prepare d input
                        Output -> prepare q input
                        _ -> return ()
                    project (projectionName name) weight input dst
                    return dst
                headA rows weight input = do
                    opReadWeight ops weight w
                    opHeadNorm ops k rows (epsilon s) w input
                    return input
                rotateA rows input = do
                    opRotate ops s pos rows input
                    return input
                attendA a b v = do
                    opAttention ops i pos a b v ab
                    return ab
                residualA input output = do
                    opAdd ops d output input
                    return input
                attentionOps = AttentionOps normalizeA projectA headA rotateA attendA residualA
            case attnPlan of
                Just plan -> runAttentionPlan plan pos
                Nothing -> do
                    _ <- expressAttention attentionOps (heads s) (kvHeads s)
                        (attnNorm views) (attnQ views) (attnK views) (attnV views)
                        (attnOutput views) (qkNorm views) x
                    return ()
            emit (show pos ++ "_attn_" ++ show i) d x
            case ffnPlan of
                Just plan -> runFFN plan pos traceFF
                Nothing -> do
                    normalize (ffnNorm views)
                    traceFF "input" d z
                    prepare d z
                    project "ffn_gate" (ffnGate views) z g
                    project "ffn_up" (ffnUp views) z u
                    traceFF "gate" f g
                    traceFF "up" f u
                    opGate ops f g u
                    traceFF "hidden" f g
                    prepare f g
                    project "ffn_down" (ffnDown views) g y
                    traceFF "down" d y
                    opAdd ops d y x
        emit (show pos ++ "_layer_" ++ show i) d x
    actions = map lower tailOps
    finish pos = forM_ actions ($ pos)
    lower (C.FinalNorm size eps) = \pos -> do
        opReadWeight ops finalNorm w
        opRms ops size eps w x
        emit (show pos ++ "_final_norm") size x
    lower (C.LMHead cols rows) = \pos -> do
        prepare cols x
        opOutput ops pos out x logits
        emit (show pos ++ "_logits") rows logits
