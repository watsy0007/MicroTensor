-- | Architecture-specific GGUF weight and shape contracts.
module GGUF.Architecture where
import GGUF.Model
import GGUF.Metadata (MetadataEntry(..), MetadataValue(..), MetadataType(Str))
import GGUF.Tensor
import GGUF.Layout
import Control.Monad (unless)

data Architecture = Llama | Qwen3 deriving (Eq, Show)
data ModelSpec = ModelSpec
    { architecture :: Architecture, embeddingDim :: Integer, feedForwardDim :: Integer
    , blocks :: Integer, heads :: Integer, kvHeads :: Integer, headDim :: Integer
    , context :: Integer, vocabulary :: Integer, epsilon :: Double, ropeTheta :: Double
    } deriving (Eq, Show)
data WeightSpec = WeightSpec String [Integer] [GGMLType] deriving (Eq, Show)

bad :: String -> IO a
bad s = ioError (userError ("GGUF architecture: " ++ s))

readSpec :: ModelDescriptor -> IO ModelSpec
readSpec m = do
    a <- case lookupMetadata "general.architecture" m of
        Just (MetadataEntry _ _ (VString "llama")) -> return Llama
        Just (MetadataEntry _ _ (VString "qwen3")) -> return Qwen3
        _ -> bad "unsupported or missing general.architecture"
    let prefix = if a == Llama then "llama." else "qwen3."
        value k = lookupMetadata (prefix ++ k) m
        positive k = case value k of
            Just (MetadataEntry _ _ (VUnsigned n)) | n > 0 -> return (toInteger n)
            _ -> bad ("missing or invalid " ++ prefix ++ k)
        optional k fallback = case value k of
            Nothing -> return fallback
            _ -> positive k
        real k fallback = case value k of
            Nothing -> maybe (bad ("missing " ++ prefix ++ k)) return fallback
            Just (MetadataEntry _ _ (VFloat x)) | x > 0 && not (isInfinite x) -> return x
            _ -> bad ("invalid " ++ prefix ++ k)
    d <- positive "embedding_length"
    f <- positive "feed_forward_length"
    b <- positive "block_count"
    h <- positive "attention.head_count"
    j <- optional "attention.head_count_kv" h
    c <- positive "context_length"
    k <- optional "attention.key_length" (d `div` h)
    v <- optional "attention.value_length" k
    r <- optional "rope.dimension_count" k
    e <- real "attention.layer_norm_rms_epsilon" Nothing
    t <- real "rope.freq_base" (Just 10000)
    n <- case lookupMetadata "tokenizer.ggml.tokens" m of
        Just (MetadataEntry _ _ (VArray Str count _ _)) | count > 0 -> return count
        _ -> bad "missing tokenizer token array"
    unless (h `mod` j == 0 && k > 0 && even k && k == v && r == k && (a /= Llama || d == h*k)) (bad "unsupported head or RoPE geometry")
    unless (b <= toInteger (length (ranges (modelLayout m))) && all (<= toInteger (maxBound :: Int)) [d,f,b,h,j,k,c,n,h*k,j*k]) (bad "configuration exceeds limits")
    return (ModelSpec a d f b h j k c n e t)

expectedWeights :: ModelSpec -> Bool -> [WeightSpec]
expectedWeights s tied = [matrix "token_embd.weight" d n, norm "output_norm.weight" d] ++
    (if tied then [] else [matrix "output.weight" d n]) ++ concatMap layer [0..blocks s-1]
  where
    d = embeddingDim s; f = feedForwardDim s; n = vocabulary s
    q = heads s * headDim s; k = kvHeads s * headDim s
    matrix name x y = WeightSpec name [x,y] [F32,Q8_0]
    norm name x = WeightSpec name [x] [F32]
    layer i = let p = "blk." ++ show i ++ "." in
        [norm (p++"attn_norm.weight") d, matrix (p++"attn_q.weight") d q,
         matrix (p++"attn_k.weight") d k, matrix (p++"attn_v.weight") d k,
         matrix (p++"attn_output.weight") q d, norm (p++"ffn_norm.weight") d,
         matrix (p++"ffn_gate.weight") d f, matrix (p++"ffn_up.weight") d f,
         matrix (p++"ffn_down.weight") f d] ++
        (if architecture s == Qwen3 then [norm (p++"attn_q_norm.weight") (headDim s), norm (p++"attn_k_norm.weight") (headDim s)] else [])

validateWeights :: ModelDescriptor -> [WeightSpec] -> [String]
validateWeights m specs = concatMap check specs ++ extras
  where
    check (WeightSpec name dims types) = case lookupTensor name m of
        Nothing -> ["missing: " ++ name]
        Just r -> let t = rangeTensor r in
            ["shape: " ++ name ++ " expected=" ++ show dims ++ " actual=" ++ show (tensorShape t) | map toInteger (tensorShape t) /= dims] ++
            ["storage: " ++ name ++ " actual=" ++ show (tensorType t) | notElem (tensorType t) types]
    extras = ["unexpected: " ++ name | r <- ranges (modelLayout m), let name = tensorName (rangeTensor r), not (any (matches name) specs)]
    matches name (WeightSpec k _ _) = name == k
