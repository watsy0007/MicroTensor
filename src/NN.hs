-- | Neural-network formulas and shape-checked projections. Weights use [output,input] layout.
module NN where
import Tensor

import Prelude hiding (exp, sqrt, sum, maximum)
import Expr

-- SiLU(x) = x / (1 + exp(-x)).
siluE :: Expr -> Expr
siluE x = x / (1 + exp (-x))

-- Stable softmax: subtract the axis maximum before exponentiation.
softmaxE :: Int -> Expr -> Expr
softmaxE axis x =
    let exponentials = exp (x - maximum axis x)
    in exponentials / sum axis exponentials

-- RMSNorm(x) = weight * (x / sqrt(mean(x^2) + epsilon)).
-- Preserve this parenthesization for strict floating-point parity.
rmsnormE :: Expr -> Expr -> Expr -> Expr
rmsnormE epsilon weight x = weight * (x / sqrt (mean (-1) (x * x) + epsilon))

swigluE :: Expr -> Expr -> Expr
swigluE gate up = siluE gate * up

softmax :: Int -> Tensor -> Graph Tensor
softmax axis = lower . softmaxE axis . Ref

silu :: Tensor -> Graph Tensor
silu = lower . siluE . Ref

rmsnorm :: Float -> Tensor -> Tensor -> Graph Tensor
rmsnorm epsilon weight x = lower (rmsnormE (Lit epsilon) (Ref weight) (Ref x))

-- Llama checkpoint convention: weights [out, in], activations [..., in].
linear :: Tensor -> Tensor -> Graph Tensor
linear weight x = case (shape weight, reverse (shape x)) of
    ([outputDim,inputDim], activationDim:batchDimsReversed) | inputDim == activationDim -> do
        flatInput <- reshape [product batchDimsReversed, inputDim] x
        transposedWeight <- transpose weight
        projected <- matmul flatInput transposedWeight
        reshape (reverse batchDimsReversed ++ [outputDim]) projected
    _ -> failGraph "linear: incompatible shapes"

-- Reference gather via one-hot projection. No new IR or backend dependency.
-- Replace with a true gather before large-vocabulary inference.
embedding :: Tensor -> [Int] -> Graph Tensor
embedding weight tokenIds = case shape weight of
    [vocabularySize,_] -> do
        check (not (null tokenIds) && all (\tokenId -> tokenId >= 0 && tokenId < vocabularySize) tokenIds) "embedding: invalid token ids"
        check (validShape [length tokenIds, vocabularySize]) "embedding: overflowing selection"
        selection <- input [length tokenIds, vocabularySize] [if tokenId == vocabularyIndex then 1 else 0 | tokenId <- tokenIds, vocabularyIndex <- [0..vocabularySize-1]]
        matmul selection weight
    _ -> failGraph "embedding: expected rank-2 weights"

-- W1 and W3 are [hidden,dim], W2 is [dim, hidden].
swiglu :: Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
swiglu gateWeight downWeight upWeight x = do
    check (shape gateWeight == shape upWeight) "swiglu: gate/up mismatch"
    case (shape gateWeight, shape downWeight) of
        ([hiddenDim,inputDim], [outputDim,downInputDim]) -> check (hiddenDim == downInputDim && inputDim == outputDim) "swiglu: down mismatch"
        _ -> failGraph "swiglu: expected rank-2 weights"
    gate <- linear gateWeight x
    up <- linear upWeight x
    lower (swigluE (Ref gate) (Ref up)) >>= linear downWeight
