-- | Pure neural network expressions. Keep the formulas shared with the Graph API.
module MicroTensor.NN (rope, causalAttention, selfAttention, embedding, linear, silu, swiglu, softmax, logSoftmax, crossEntropy, rmsnorm, sequential) where

import MicroTensor (Expr, share, meanAll, tensor, scalar, reshape, permute, expand, matmul, batchMatmul)
import Attention (rotaryAngles, causalBias)
import qualified Expr as E
import qualified NN as N

-- | Table [vocabulary,width] and integer-valued FP32 IDs of any shape.
embedding :: Expr -> Expr -> Expr
embedding = E.EmbeddingE

-- | Weights [out,in] followed by activations [...,in].
linear :: Expr -> Expr -> Expr
linear = N.linearE

silu :: Expr -> Expr
silu = N.siluE

-- | Combine already projected gate and up activations: SiLU(gate) * up.
swiglu :: Expr -> Expr -> Expr
swiglu = N.swigluE

-- | Stable softmax along an axis. The common shift has zero adjoint.
softmax :: Int -> Expr -> Expr
softmax = N.softmaxE

-- | Compute in shifted coordinates to avoid log(0) and cancellation.
logSoftmax :: Int -> Expr -> Expr
logSoftmax axis x =
    let z = x - E.ShiftMaxE axis x
    in z - E.log (E.sum axis (E.exp z))

-- | Mean over all examples. Last axis holds classes. Supply logits first
-- and equally shaped dense targets (one-hot or probability distributions).
crossEntropy :: Expr -> Expr -> Expr
crossEntropy logits targets =
    negate (meanAll (E.sum (-1) (E.ExactMulE targets (logSoftmax (-1) logits))))

-- | Epsilon, scale and input. Normalize the last axis.
rmsnorm :: Expr -> Expr -> Expr -> Expr
rmsnorm = N.rmsnormE

-- | Apply layers left to right, lowering each input once. Each layer has
-- its own sharing scope. The empty sequence is the identity.
sequential :: [Expr -> Expr] -> Expr -> Expr
sequential layers x = foldl share x layers

-- | Llama adjacent-pair rotation on [batch,heads,time,width].
rope :: Float -> Int -> Expr -> Expr
rope base start x = E.WithShapeE x $ \dims input -> case dims of
    [b,h,t,d] | even d && base > 0 && not (isInfinite base)
                && start >= 0 && start <= maxBound - (t-1) ->
        let angles = rotaryAngles base start t d
            factors f = tensor [t,d `div` 2,1] (map f angles)
            rotate = tensor [2,2] [0,1,-1,0]
        in share (reshape [b,h,t,d `div` 2,2] input) $ \pairs ->
            reshape dims (pairs * factors cos + matmul pairs rotate * factors sin)
    _ -> E.InvalidE "rope: expected valid base, position and even head width"

-- | Full-sequence scaled attention on [batch,heads,time,width].
-- Adjacent query heads share a KV head when the head counts differ.
causalAttention :: Expr -> Expr -> Expr -> Expr
causalAttention q k v = E.WithShapeE q $ \qs query ->
    E.WithShapeE k $ \ks key -> E.WithShapeE v $ \vs value ->
    case (qs,ks) of
        ([b,h,t,d],[bk,j,tk,dk])
            | ks == vs && b == bk && t == tk && d == dk && h `mod` j == 0 ->
                let grouped = [b,j,h `div` j,t,d]
                    kv = expand grouped . reshape [b,j,1,t,d]
                    keys = permute [0,1,2,4,3] (kv key)
                    scores = batchMatmul (reshape grouped query) keys
                    mask = tensor [t,t] (causalBias 0 t t)
                    scaled = scores * scalar (1 / sqrt (fromIntegral d)) + mask
                in share scaled $ \z ->
                    reshape qs (batchMatmul (softmax (-1) z) (kv value))
        _ -> E.InvalidE "causalAttention: incompatible Q/K/V shapes"

-- | Base, query and KV head counts, Q/K/V/output weights, then [batch,time,model].
-- Normalization and the residual connection belong to the caller.
selfAttention :: Float -> Int -> Int -> Expr -> Expr -> Expr -> Expr -> Expr -> Expr
selfAttention base heads kvHeads wq wk wv wo x = E.WithShapeE x $ \dims input ->
    case dims of
        [b,t,m] | heads > 0 && kvHeads > 0 && heads `mod` kvHeads == 0
                  && m `mod` heads == 0 ->
            let d = m `div` heads
                split n w = permute [0,2,1,3] (reshape [b,t,n,d] (linear w input))
                q = rope base 0 (split heads wq)
                k = rope base 0 (split kvHeads wk)
                v = split kvHeads wv
                merged = reshape dims (permute [0,2,1,3] (causalAttention q k v))
            in E.WithShapeE (linear wo merged) $ \s y ->
                if s == dims then y else E.InvalidE "selfAttention: invalid output projection"
        _ -> E.InvalidE "selfAttention: invalid input or head counts"
