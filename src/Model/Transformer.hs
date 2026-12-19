module Model.Transformer where
import GGUF.Architecture (ModelSpec(..), Architecture(..))
import Control.Monad (forM_)

-- Pure logical weight bindings; the same record holds resolved backend views.
data LayerWeights w = LayerWeights
    { attnNorm :: w, attnQ :: w, attnK :: w, attnV :: w, attnOutput :: w
    , ffnNorm :: w, ffnGate :: w, ffnUp :: w, ffnDown :: w
    , qkNorm :: Maybe (w,w)
    }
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

-- Backend operations are bound once per prepared session. Projection receives
-- a layer index for precision policy; preparation may cache quantized input.
data TransformerOps w b = TransformerOps
    { opEmbedding :: w -> Integer -> b -> IO ()
    , opReadWeight :: w -> b -> IO ()
    , opCopy :: Integer -> b -> b -> IO ()
    , opAdd :: Integer -> b -> b -> IO ()
    , opRms :: Integer -> Double -> b -> b -> IO ()
    , opHeadNorm :: Integer -> Integer -> Double -> b -> b -> IO ()
    , opRotate :: ModelSpec -> Integer -> Integer -> b -> IO ()
    , opAttention :: Integer -> Integer -> b -> b -> b -> b -> IO ()
    , opGate :: Integer -> b -> b -> IO ()
    , opPrepare :: Integer -> b -> IO ()
    , opProject :: Integer -> Integer -> String -> w -> b -> b -> IO ()
    , opOutput :: Integer -> w -> b -> b -> IO ()
    , opEmit :: String -> Integer -> b -> IO ()
    }

-- Logical workspace roles. Physical allocation and KV state belong to backend.
data TransformerBuffers b = TransformerBuffers b b b b b b b b b b b

transformerStep :: ModelSpec -> [(Integer, LayerWeights w)] -> w -> w -> w
    -> TransformerOps w b -> TransformerBuffers b -> Integer -> Integer -> IO ()
transformerStep s layers emb finalNorm out ops (TransformerBuffers x z w vb ab qb kb y g u logits) pos token = do
    let d = embeddingDim s; f = feedForwardDim s; k = headDim s; q = heads s*k
        emit = opEmit ops
        prepare = opPrepare ops
        normalize weight = do
            opReadWeight ops weight w
            opCopy ops d x z
            opRms ops d (epsilon s) w z
    opEmbedding ops emb token x
    emit (show pos ++ "_embedding") d x
    forM_ layers $ \(i, views) -> do
        let project = opProject ops i pos
            traceFF name n buf = if i == blocks s-1 then emit (show pos ++ "_ffn27_" ++ name) n buf else return ()
        normalize (attnNorm views)
        prepare d z
        project "attn_q" (attnQ views) z qb
        project "attn_k" (attnK views) z kb
        project "attn_v" (attnV views) z vb
        case qkNorm views of
            Just (qn, kn) -> do
                opReadWeight ops qn w
                opHeadNorm ops k (heads s) (epsilon s) w qb
                opReadWeight ops kn w
                opHeadNorm ops k (kvHeads s) (epsilon s) w kb
            Nothing -> return ()
        opRotate ops s pos (heads s) qb
        opRotate ops s pos (kvHeads s) kb
        opAttention ops i pos qb kb vb ab
        prepare q ab
        project "attn_output" (attnOutput views) ab y
        opAdd ops d y x
        emit (show pos ++ "_attn_" ++ show i) d x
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
    opReadWeight ops finalNorm w
    opRms ops d (epsilon s) w x
    emit (show pos ++ "_final_norm") d x
    prepare d x
    opOutput ops pos out x logits
    emit (show pos ++ "_logits") (vocabulary s) logits
