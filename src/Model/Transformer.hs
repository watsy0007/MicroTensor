module Model.Transformer where
import GGUF.Architecture (ModelSpec(..), Architecture(..))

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
