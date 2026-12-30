-- | Reference rotary embeddings and grouped causal attention; the dynamic path uses capacity-shaped prefix primitives.
module Attention (rotaryAngles, causalBias, rope, ropeWith, attention, dynamicAttention, selfAttention) where
import Tensor
import NN (linear, softmaxE)
import Expr (Expr(..), lower)
import qualified Expr as E

rotaryAngles :: Float -> Int -> Int -> Int -> [Float]
rotaryAngles base start sequenceLength headDim =
    [ fromIntegral (start+position) / base ** (fromIntegral (2*pairIndex) / fromIntegral headDim)
    | position <- [0..sequenceLength-1]
    , pairIndex <- [0..headDim `div` 2-1]
    ]

causalBias :: Int -> Int -> Int -> [Float]
causalBias offset queryLength keyLength =
    [ if keyIndex <= offset+queryIndex then 0 else negate (1/0)
    | queryIndex <- [0..queryLength-1]
    , keyIndex <- [0..keyLength-1]
    ]

-- Adjacent-pair Llama/llama2.c convention. Positions are absolute.
rope :: Float -> Int -> Tensor -> Graph Tensor
rope base start x = case shape x of
    [sequenceLength,heads,headDim] -> do
        check (even headDim && headDim > 0 && base > 0 && not (isInfinite base) && start >= 0 && start <= maxBound - (sequenceLength-1)) "rope: invalid configuration"
        -- theta(position,i) = position / base^(2*i/headDim).
        let angles = rotaryAngles base start sequenceLength headDim
        cosines <- input [sequenceLength,1,headDim `div` 2,1] (map cos angles)
        sines <- input [sequenceLength,1,headDim `div` 2,1] (map sin angles)
        ropeWith cosines sines x
    _ -> failGraph "rope: expected [seq,heads,dim]"

-- Runtime cosine/sine tensors; position is not part of the graph.
ropeWith :: Tensor -> Tensor -> Tensor -> Graph Tensor
ropeWith cosines sines x = case shape x of
    [sequenceLength,heads,headDim] -> do
        check (even headDim && headDim > 0 && shape cosines == [sequenceLength,1,headDim `div` 2,1] && shape sines == shape cosines) "rope: invalid slots"
        pairs <- reshape [sequenceLength,heads,headDim `div` 2,2] x
        flatPairs <- reshape [numel (shape x) `div` 2,2] pairs
        -- Row-vector multiplication maps (a,b) to (-b,a).
        rotation <- input [2,2] [0,1,-1,0]
        rotatedPairs <- matmul flatPairs rotation >>= reshape [sequenceLength,heads,headDim `div` 2,2]
        lower (Ref pairs * Ref cosines + Ref rotatedPairs * Ref sines) >>= reshape [sequenceLength,heads,headDim]
    _ -> failGraph "rope: expected [seq,heads,dim]"

-- Query positions start at offset; keys start at zero.
-- grouped broadcast avoids physically repeating K/V before contraction.
attention :: Int -> Tensor -> Tensor -> Tensor -> Graph Tensor
attention offset q k v = case (shape q, shape k, shape v) of
    ([queryLength,queryHeads,headDim],[keyLength,kvHeads,keyDim],valueShape) -> do
        check (valueShape == shape k && headDim == keyDim && queryHeads `mod` kvHeads == 0 && offset >= 0 && offset <= keyLength && queryLength <= keyLength-offset) "attention: incompatible shapes or positions"
        let headsPerGroup = queryHeads `div` kvHeads
        -- Broadcast product: [kvHead,group,query,key,feature].
        -- Contract feature to obtain scores; contract key to obtain output.
        groupedQueries <-
            reshape [queryLength,kvHeads,headsPerGroup,headDim] q
            >>= permute [1,2,0,3]
            >>= reshape [kvHeads,headsPerGroup,queryLength,1,headDim]
        groupedKeys <- permute [1,0,2] k >>= reshape [kvHeads,1,1,keyLength,headDim]
        scores <- lower (E.sum (-1) (Ref groupedQueries * Ref groupedKeys)) >>= reshape [kvHeads,headsPerGroup,queryLength,keyLength]
        let scale = 1 / sqrt (fromIntegral headDim)
        mask <- input [1,1,queryLength,keyLength] (causalBias offset queryLength keyLength)
        probabilities <- lower (softmaxE (-1) (Ref scores * Lit scale + Ref mask))
        expandedProbabilities <- reshape [kvHeads,headsPerGroup,queryLength,keyLength,1] probabilities
        values <- permute [1,0,2] v >>= reshape [kvHeads,1,1,keyLength,headDim]
        groupedOutput <- lower (E.sum 3 (Ref expandedProbabilities * Ref values)) >>= reshape [kvHeads,headsPerGroup,queryLength,headDim]
        permute [2,0,1,3] groupedOutput >>= reshape [queryLength,queryHeads,headDim]
    _ -> failGraph "attention: expected rank-3 Q/K/V"

-- Full causal self-attention without norm or residual.
selfAttention :: Float -> Int -> Int -> Tensor -> Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
selfAttention base queryHeads kvHeads queryWeight keyWeight valueWeight outputWeight x = case shape x of
    [sequenceLength,modelDim] -> do
        check (queryHeads > 0 && kvHeads > 0 && modelDim `mod` queryHeads == 0 && queryHeads `mod` kvHeads == 0) "selfAttention: invalid heads"
        let headDim = modelDim `div` queryHeads
        check (shape queryWeight == [modelDim,modelDim] && shape keyWeight == [kvHeads*headDim,modelDim] && shape valueWeight == [kvHeads*headDim,modelDim] && shape outputWeight == [modelDim,modelDim]) "selfAttention: invalid weights"
        q <- linear queryWeight x >>= reshape [sequenceLength,queryHeads,headDim] >>= rope base 0
        k <- linear keyWeight x >>= reshape [sequenceLength,kvHeads,headDim] >>= rope base 0
        v <- linear valueWeight x >>= reshape [sequenceLength,kvHeads,headDim]
        attention 0 q k v >>= reshape [sequenceLength,modelDim] >>= linear outputWeight
    _ -> failGraph "selfAttention: expected [seq,modelDim]"
 

-- Single-query causal attention: all rows in the valid prefix are visible.
dynamicAttention :: Tensor -> Tensor -> Tensor -> Tensor -> Graph Tensor
dynamicAttention prefixLength q k v = do
    check (shape k == shape v) "dynamic attention K/V mismatch"
    scores <- prefixScores q k prefixLength
    probabilities <- prefixSoftmax scores prefixLength
    prefixValues probabilities v prefixLength
