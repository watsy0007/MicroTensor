module Model.Transformer
    ( LayerWeights(..), TransformerOps(..), TransformerBuffers(..)
    , TransformerPlan(..), transformerPlan, prepareLayer
    , transformerStep, prepareTransformerStep, prepareTransformerStepSelective
    , prepareTransformerPhases, runPhases
    ) where
import Model.TransformerTypes
import Model.FFNPlan
import Model.AttentionExpression
import Model.AttentionPlan
import Model.LayerPlan
import System.Environment (lookupEnv)
import GGUF.Architecture (ModelSpec(..), Architecture(..))
import Control.Monad (forM_, when)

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
    -> IO (Integer -> Integer -> IO (), [Integer -> IO ()], Integer -> IO ())
prepareTransformerPhases s layers emb finalNorm out ops buffers = do
    mode <- lookupEnv "MT_FFN_PLAN"
    attentionMode <- lookupEnv "MT_ATTENTION_PLAN"
    layerMode <- lookupEnv "MT_LAYER_PLAN"
    let valid m = m == Nothing || m == Just "legacy" || m == Just "planned"
    if valid mode && valid attentionMode && (layerMode == Nothing || layerMode == Just "split" || layerMode == Just "unified") then return () else ioError (userError "invalid plan mode")
    case mapM (bind mode attentionMode layerMode) layers of
        Left err -> ioError (userError err)
        Right bound -> return (transformerPhases s bound emb finalNorm out ops buffers)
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

transformerStepWith :: ModelSpec -> [(Integer, LayerWeights w, Maybe (FFNPlan b), Maybe (AttentionPlan b), Maybe (LayerPlan b))] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> Bool -> Integer -> Integer -> IO ()
transformerStepWith s layers emb finalNorm out ops buffers =
    runPhases (transformerPhases s layers emb finalNorm out ops buffers)

runPhases (embed, layers, finish) wantLogits pos token = do
    embed pos token
    forM_ layers ($ pos)
    when wantLogits (finish pos)

transformerPhases s layers emb finalNorm out ops (TransformerBuffers x z w vb ab qb kb y g u logits) =
    (embed, map layer layers, finish)
  where
    d = embeddingDim s; f = feedForwardDim s; k = headDim s; q = heads s*k
    emit = opEmit ops
    prepare = opPrepare ops
    normalize weight = do
        opReadWeight ops weight w
        opCopy ops d x z
        opRms ops d (epsilon s) w z
    embed pos token = do
        opEmbedding ops emb token x
        emit (show pos ++ "_embedding") d x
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
    finish pos = do
        opReadWeight ops finalNorm w
        opRms ops d (epsilon s) w x
        emit (show pos ++ "_final_norm") d x
        prepare d x
        opOutput ops pos out x logits
        emit (show pos ++ "_logits") (vocabulary s) logits
