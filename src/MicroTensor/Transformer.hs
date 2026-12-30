-- | Fixed-context, tied-weight Llama decoder. All expressions are pure.
module MicroTensor.Transformer
    ( Config(..), modelSpec, schema, initialize, transformer ) where

import Llama (Config(..), checkConfig)
import qualified GGUF.Architecture as G
import qualified Model.Transformer as M
import MicroTensor (Expr, Shape, scalar, share)
import MicroTensor.NN (embedding, linear, rmsnorm, selfAttention, sequential, swiglu)
import qualified Expr as E

modelSpec :: Config -> Either String G.ModelSpec
modelSpec c = do
    checkConfig c
    if vocabSize c > 16777216 then Left "transformer: vocabulary exceeds FP32 ID range"
    else return (G.ModelSpec G.Llama (dim modelDim) (dim hiddenDim) (dim layerCount)
         (dim queryHeads) (dim kvHeads) (dim modelDim `div` dim queryHeads)
         (dim contextLength) (dim vocabSize) (realToFrac (normEps c)) (realToFrac (ropeBase c)))
  where dim f = toInteger (f c)

-- GGUF lists the contiguous dimension first. Training uses row-major shapes.
schema :: Config -> Either String [(String,Shape)]
schema c = do
    spec <- modelSpec c
    return [(name,map fromInteger (reverse dims)) | G.WeightSpec name dims _ <- G.expectedWeights spec True]

-- One deterministic Park-Miller stream in schema order, Xavier uniform
-- matrices and unit RMSNorm scales. No optimizer or session state here.
initialize :: Config -> Int -> Either String [(String,[Float])]
initialize c seed = do
    fields <- schema c
    return (draw fields (tail (iterate next (1 + seed `mod` 2147483646))))
  where
    next x = (48271*x) `mod` 2147483647
    draw [] _ = []
    draw ((name,[n]):rest) stream = (name,replicate n 1) : draw rest stream
    draw ((name,[rows,cols]):rest) stream =
        let bound = sqrt (6 / fromIntegral (rows+cols))
            (xs,remaining) = splitAt (rows*cols) stream
            scale x = bound * (2*fromIntegral x/2147483647 - 1)
        in (name,map scale xs) : draw rest remaining
    draw _ _ = error "unexpected Llama parameter rank"

-- | Supply a named weight lookup and [batch,time] token IDs.
-- The embedding table also projects the final hidden states to logits.
transformer :: Config -> (String -> Expr) -> Expr -> Expr
transformer c get ids = case modelSpec c of
    Left message -> E.InvalidE message
    Right spec -> E.WithShapeE ids $ \dims tokens -> case dims of
        [_,t] | t <= contextLength c ->
            let layers = map (block . snd) (M.planLayers (M.transformerPlan spec True))
                table = get "token_embd.weight"
                hidden = sequential layers (embedding table tokens)
            in share hidden $ \x -> linear table (norm "output_norm.weight" x)
        _ -> E.InvalidE "transformer: expected [batch,time] within context"
  where
    norm name = rmsnorm (scalar (normEps c)) (get name)
    block w x =
        let attention = selfAttention (ropeBase c) (queryHeads c) (kvHeads c)
                (get (M.attnQ w)) (get (M.attnK w)) (get (M.attnV w)) (get (M.attnOutput w))
            ffn z = linear (get (M.ffnDown w))
                (swiglu (linear (get (M.ffnGate w)) z) (linear (get (M.ffnUp w)) z))
        in share (x + attention (norm (M.attnNorm w) x)) $ \y ->
            share (norm (M.ffnNorm w) y) $ \z -> y + ffn z
