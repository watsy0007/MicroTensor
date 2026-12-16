-- Fixed-shape, position-independent batched linear subgraphs.
module BatchGraph (projectQKV, feedForward) where
import Tensor
import Llama
import NN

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
