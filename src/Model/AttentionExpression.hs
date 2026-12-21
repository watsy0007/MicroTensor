-- | Backend-independent attention expression, including optional head normalization and prefix attention.
module Model.AttentionExpression (AttentionProjection(..), projectionName, AttentionOps(..), expressAttention) where

data AttentionProjection = Query | Key | Value | Output deriving (Eq,Show)

projectionName :: AttentionProjection -> String
projectionName Query = "attn_q"
projectionName Key = "attn_k"
projectionName Value = "attn_v"
projectionName Output = "attn_output"

-- Projection preparation belongs to the interpreter; prefix update remains atomic.
data AttentionOps m v w = AttentionOps
    { normalizeAttention :: w -> v -> m v
    , projectAttention :: AttentionProjection -> w -> v -> m v
    , normalizeHead :: Integer -> w -> v -> m v
    , rotateAttention :: Integer -> v -> m v
    , attendPrefix :: v -> v -> v -> m v
    , residualAttention :: v -> v -> m v
    }

expressAttention :: Monad m => AttentionOps m v w
    -> Integer -> Integer
    -> w -> w -> w -> w -> w -> Maybe (w,w) -> v -> m v
expressAttention ops queryHeads kvHeads norm queryWeight keyWeight valueWeight outputWeight norms x = do
    normalized <- normalizeAttention ops norm x
    query <- projectAttention ops Query queryWeight normalized
    key <- projectAttention ops Key keyWeight normalized
    value <- projectAttention ops Value valueWeight normalized
    (normalizedQuery,normalizedKey) <- case norms of
        Nothing -> return (query,key)
        Just (queryNorm,keyNorm) -> do
            queryResult <- normalizeHead ops queryHeads queryNorm query
            keyResult <- normalizeHead ops kvHeads keyNorm key
            return (queryResult,keyResult)
    rotatedQuery <- rotateAttention ops queryHeads normalizedQuery
    rotatedKey <- rotateAttention ops kvHeads normalizedKey
    context <- attendPrefix ops rotatedQuery rotatedKey value
    output <- projectAttention ops Output outputWeight context
    residualAttention ops x output
