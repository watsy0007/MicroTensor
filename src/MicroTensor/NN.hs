-- | Pure neural network expressions. Keep the formulas shared with the Graph API.
module MicroTensor.NN (linear, silu, swiglu, softmax, rmsnorm, sequential) where

import MicroTensor (Expr, share)
import qualified NN as N

-- | Weights [out,in] followed by activations [...,in].
linear :: Expr -> Expr -> Expr
linear = N.linearE

silu :: Expr -> Expr
silu = N.siluE

-- | Combine already projected gate and up activations: SiLU(gate) * up.
swiglu :: Expr -> Expr -> Expr
swiglu = N.swigluE

-- | Stable softmax along an axis. Maximum currently has no reverse rule.
softmax :: Int -> Expr -> Expr
softmax = N.softmaxE

-- | Epsilon, scale and input. Normalize the last axis.
rmsnorm :: Expr -> Expr -> Expr -> Expr
rmsnorm = N.rmsnormE

-- | Apply layers left to right, lowering each input once. Each layer has
-- its own sharing scope. The empty sequence is the identity.
sequential :: [Expr -> Expr] -> Expr -> Expr
sequential layers x = foldl share x layers
