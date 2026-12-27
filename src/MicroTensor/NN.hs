-- | Pure neural network expressions. Keep the formulas shared with the Graph API.
module MicroTensor.NN (linear, silu, swiglu, softmax, rmsnorm) where

import Expr (Expr)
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
