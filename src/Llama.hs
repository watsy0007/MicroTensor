module Llama (Config(..), LayerWeights(..), ModelWeights(..), checkConfig, validateConfig,
    block, hiddenStates, hiddenFrom, forward) where
import Control.Monad (unless)
import Tensor hiding (embedding)
import NN
import Attention

data Config = Config
    { modelDim :: Int, hiddenDim :: Int, layerCount :: Int
    , queryHeads :: Int, kvHeads :: Int, vocabSize :: Int
    , contextLength :: Int, normEps :: Float, ropeBase :: Float
    } deriving (Eq, Show)

data LayerWeights = LayerWeights
    { attNorm :: Tensor, wq :: Tensor, wk :: Tensor, wv :: Tensor, wo :: Tensor
    , ffnNorm :: Tensor, w1 :: Tensor, w2 :: Tensor, w3 :: Tensor }

data ModelWeights = ModelWeights
    { tokenEmbedding :: Tensor, layers :: [LayerWeights]
    , finalNorm :: Tensor, outputWeight :: Tensor }

validateConfig :: Config -> Graph ()
validateConfig c = either failGraph return (checkConfig c)

-- Share geometry checks with the functional training model before allocation.
checkConfig :: Config -> Either String ()
checkConfig c = do
    let require condition message = unless condition (Left message)
    let m = modelDim c; h = queryHeads c; j = kvHeads c
    require (all (>0) [m,hiddenDim c,layerCount c,h,j,vocabSize c,contextLength c]) "llama: nonpositive configuration"
    require (m `mod` h == 0 && h `mod` j == 0 && even (m `div` h)) "llama: invalid heads"
    require (normEps c > 0 && not (isInfinite (normEps c)) && ropeBase c > 0 && not (isInfinite (ropeBase c))) "llama: invalid epsilon or rope base"
    require (all validShape [[m,m],[hiddenDim c,m],[vocabSize c,m],[contextLength c,m]]) "llama: overflowing configuration"

validateLayer :: Config -> LayerWeights -> Graph ()
validateLayer c w = do
    let m = modelDim c; f = hiddenDim c; k = kvHeads c * (m `div` queryHeads c)
    check (map shape [attNorm w,wq w,wk w,wv w,wo w,ffnNorm w,w1 w,w2 w,w3 w] == [[m],[m,m],[k,m],[k,m],[m,m],[m],[f,m],[m,f],[f,m]]) "llama: invalid layer weights"

block :: Config -> LayerWeights -> Tensor -> Graph Tensor
block c w x = do
    validateConfig c
    validateLayer c w
    case shape x of
        [t,m] -> check (m == modelDim c && t <= contextLength c) "llama: invalid block input"
        _ -> failGraph "llama: expected rank-2 block input"
    a <- rmsnorm (normEps c) (attNorm w) x
         >>= selfAttention (ropeBase c) (queryHeads c) (kvHeads c) (wq w) (wk w) (wv w) (wo w)
    y <- add x a
    f <- rmsnorm (normEps c) (ffnNorm w) y >>= swiglu (w1 w) (w2 w) (w3 w)
    add y f

-- Final normalized hidden states, before the vocabulary projection.
hiddenStates :: Config -> ModelWeights -> [Int] -> Graph Tensor
hiddenStates c w ids = do
    validateConfig c
    let m = modelDim c; v = vocabSize c
    check (length (layers w) == layerCount c) "llama: invalid layer count"
    check (shape (tokenEmbedding w) == [v,m] && shape (outputWeight w) == [v,m] && shape (finalNorm w) == [m]) "llama: invalid model weights"
    check (not (null ids) && length ids <= contextLength c) "llama: invalid sequence length"
    x <- embedding (tokenEmbedding w) ids
    hiddenFrom c w x

-- Forward from already gathered token embeddings.
hiddenFrom :: Config -> ModelWeights -> Tensor -> Graph Tensor
hiddenFrom c w x = do
    validateConfig c
    check (length (layers w) == layerCount c && shape (finalNorm w) == [modelDim c]) "llama: invalid model weights"
    case shape x of
        [t,m] -> check (m == modelDim c && t <= contextLength c) "llama: invalid embeddings"
        _ -> failGraph "llama: expected embeddings"
    y <- applyLayers x (layers w)
    rmsnorm (normEps c) (finalNorm w) y
  where
    applyLayers x [] = return x
    applyLayers x (l:ls) = block c l x >>= \y -> applyLayers y ls

-- Logits for every position. Tied output weights reuse the embedding Tensor.
forward :: Config -> ModelWeights -> [Int] -> Graph Tensor
forward c w ids = hiddenStates c w ids >>= linear (outputWeight w)
