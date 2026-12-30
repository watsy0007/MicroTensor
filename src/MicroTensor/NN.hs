-- | Pure neural network expressions. Keep the formulas shared with the Graph API.
module MicroTensor.NN (embedding, linear, silu, swiglu, softmax, logSoftmax, crossEntropy, rmsnorm, sequential) where

import MicroTensor (Expr, share, meanAll)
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
