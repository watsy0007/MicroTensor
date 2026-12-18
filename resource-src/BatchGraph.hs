-- Fixed-shape, position-independent batched linear subgraphs.
module BatchGraph (projectQKV, projectQKVRope, ropeRows, feedForward) where
import Tensor
import Llama
import NN
import Attention (ropeWith)

-- RoPE and cache writes are deliberately outside this graph.
projectQKV :: Config -> LayerWeights -> Tensor -> Graph [Tensor]
projectQKV c w x = do
    validateConfig c
    case shape x of
        [b,m] -> do
            check (m == modelDim c && b <= contextLength c) "batch projection shape"
            let h = queryHeads c; j = kvHeads c; d = m `div` h
            check (map shape [attNorm w,wq w,wk w,wv w] == [[m],[m,m],[j*d,m],[j*d,m]]) "batch projection weights"
            a <- rmsnorm (normEps c) (attNorm w) x
            q <- linear (wq w) a >>= reshape [b,h,d]
            k <- linear (wk w) a >>= reshape [b,j,d]
            v <- linear (wv w) a >>= reshape [b,j,d]
            return [q,k,v]
        _ -> failGraph "batch projection rank"

-- Input is the post-attention residual, not the original embedding.
feedForward :: Config -> LayerWeights -> Tensor -> Graph Tensor
feedForward c w x = do
    validateConfig c
    case shape x of
        [b,m] -> do
            let f = hiddenDim c
            check (m == modelDim c && b <= contextLength c) "batch FFN shape"
            check (map shape [ffnNorm w,w1 w,w2 w,w3 w] == [[m],[f,m],[m,f],[f,m]]) "batch FFN weights"
            z <- rmsnorm (normEps c) (ffnNorm w) x >>= swiglu (w1 w) (w2 w) (w3 w)
            add x z
        _ -> failGraph "batch FFN rank"

-- Runtime position slots shared by Q and K; V is not rotated.
projectQKVRope :: Config -> LayerWeights -> Tensor -> Tensor -> Tensor -> Graph [Tensor]
projectQKVRope c w co si x = do
    xs <- projectQKV c w x
    case xs of
        [q,k,v] -> do
            qr <- ropeWith co si q
            kr <- ropeWith co si k
            return [qr,kr,v]
        _ -> failGraph "batch QKV arity"

-- Row-major [batch,1,headDim/2,1], absolute positions.
ropeRows :: Config -> Int -> Int -> Either String ([Float],[Float])
ropeRows c start b
    | h <= 0 || m <= 0 = Left "invalid rope dimensions"
    | m `mod` h /= 0 || odd d || d <= 0 = Left "invalid rope head dimension"
    | not (base > 0) || isInfinite base = Left "invalid rope base"
    | b <= 0 || b > cap || start < 0 || start > cap-b = Left "invalid rope positions"
    | not (validShape [b,d `div` 2]) = Left "rope shape overflow"
    | otherwise = Right (map cos angles,map sin angles)
  where
    h = queryHeads c; m = modelDim c; d = m `div` h
    base = ropeBase c; cap = contextLength c
    angles = [fromIntegral (start+t) / base ** (fromIntegral (2*i) / fromIntegral d) | t <- [0..b-1], i <- [0..d `div` 2-1]]
