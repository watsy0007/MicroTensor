-- | Reference rotary embeddings and grouped causal attention; the dynamic path uses capacity-shaped prefix primitives.
module Attention (rope, ropeWith, attention, dynamicAttention, selfAttention) where
import Tensor
import NN (linear, softmaxE)
import Expr (Expr(..), lower)
import qualified Expr as E

-- Adjacent-pair Llama/llama2.c convention. Positions are absolute.
rope :: Float -> Int -> Tensor -> Graph Tensor
rope base start x = case shape x of
    [t,h,d] -> do
        check (even d && d > 0 && base > 0 && not (isInfinite base) && start >= 0 && start <= maxBound - (t-1)) "rope: invalid configuration"
        let angles = [fromIntegral (start+p) / base ** (fromIntegral (2*i) / fromIntegral d) | p <- [0..t-1], i <- [0..d `div` 2-1]]
        c <- input [t,1,d `div` 2,1] (map cos angles)
        s <- input [t,1,d `div` 2,1] (map sin angles)
        ropeWith c s x
    _ -> failGraph "rope: expected [seq,heads,dim]"

-- Runtime cosine/sine tensors; position is not part of the graph.
ropeWith :: Tensor -> Tensor -> Tensor -> Graph Tensor
ropeWith c s x = case shape x of
    [t,h,d] -> do
        check (even d && d > 0 && shape c == [t,1,d `div` 2,1] && shape s == shape c) "rope: invalid slots"
        a <- reshape [t,h,d `div` 2,2] x
        flat <- reshape [numel (shape x) `div` 2,2] a
        rot <- input [2,2] [0,1,-1,0]
        b <- matmul flat rot >>= reshape [t,h,d `div` 2,2]
        lower (Ref a * Ref c + Ref b * Ref s) >>= reshape [t,h,d]
    _ -> failGraph "rope: expected [seq,heads,dim]"

-- Query positions start at offset; keys start at zero.
-- grouped broadcast avoids physically repeating K/V before contraction.
attention :: Int -> Tensor -> Tensor -> Tensor -> Graph Tensor
attention offset q k v = case (shape q, shape k, shape v) of
    ([t,h,d],[n,j,e],sv) -> do
        check (sv == shape k && d == e && h `mod` j == 0 && offset >= 0 && offset <= n && t <= n-offset) "attention: incompatible shapes or positions"
        let g = h `div` j
        -- [kvHead,group,query,key,feature]
        a <- reshape [t,j,g,d] q >>= permute [1,2,0,3] >>= reshape [j,g,t,1,d]
        b <- permute [1,0,2] k >>= reshape [j,1,1,n,d]
        scores <- lower (E.sum (-1) (Ref a * Ref b)) >>= reshape [j,g,t,n]
        let scale = 1 / sqrt (fromIntegral d)
        mask <- input [1,1,t,n] [if ki <= offset+qi then 0 else negate (1/0) | qi <- [0..t-1],ki <- [0..n-1]]
        probs <- lower (softmaxE (-1) (Ref scores * Lit scale + Ref mask))
        p <- reshape [j,g,t,n,1] probs
        values <- permute [1,0,2] v >>= reshape [j,1,1,n,d]
        y <- lower (E.sum 3 (Ref p * Ref values)) >>= reshape [j,g,t,d]
        permute [2,0,1,3] y >>= reshape [t,h,d]
    _ -> failGraph "attention: expected rank-3 Q/K/V"

-- Full causal self-attention without norm or residual.
selfAttention :: Float -> Int -> Int -> Tensor -> Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
selfAttention base h j wq wk wv wo x = case shape x of
    [t,m] -> do
        check (h > 0 && j > 0 && m `mod` h == 0 && h `mod` j == 0) "selfAttention: invalid heads"
        let d = m `div` h
        check (shape wq == [m,m] && shape wk == [j*d,m] && shape wv == [j*d,m] && shape wo == [m,m]) "selfAttention: invalid weights"
        q <- linear wq x >>= reshape [t,h,d] >>= rope base 0
        k <- linear wk x >>= reshape [t,j,d] >>= rope base 0
        v <- linear wv x >>= reshape [t,j,d]
        attention 0 q k v >>= reshape [t,m] >>= linear wo
    _ -> failGraph "selfAttention: expected [seq,modelDim]"
 

-- Single-query causal attention: all rows in the valid prefix are visible.
dynamicAttention :: Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
dynamicAttention n q k v = do
    check (shape k == shape v) "dynamic attention K/V mismatch"
    scores <- prefixScores q k n
    probs <- prefixSoftmax scores n
    prefixValues probs v n
