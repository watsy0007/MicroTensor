module Model.AttentionExpression (AttentionProjection(..), projectionName, AttentionOps(..), expressAttention) where

data AttentionProjection = Query | Key | Value | Output deriving (Eq,Show)

projectionName :: AttentionProjection -> String
projectionName Query = "attn_q"
projectionName Key = "attn_k"
projectionName Value = "attn_v"
projectionName Output = "attn_output"

-- Preparation and prefix update remain explicit until scheduling and state
-- dependencies are represented by the model compiler.
data AttentionOps m v w = AttentionOps
    { normalizeAttention :: w -> v -> m v
    , prepareAttention :: Integer -> v -> m v
    , projectAttention :: AttentionProjection -> w -> v -> m v
    , normalizeHead :: Integer -> w -> v -> m v
    , rotateAttention :: Integer -> v -> m v
    , attendPrefix :: v -> v -> v -> m v
    , residualAttention :: v -> v -> m v
    }

expressAttention :: Monad m => AttentionOps m v w
    -> Integer -> Integer -> Integer -> Integer
    -> w -> w -> w -> w -> w -> Maybe (w,w) -> v -> m v
expressAttention ops d q h kh norm wq wk wv wo norms x = do
    z <- normalizeAttention ops norm x
    p <- prepareAttention ops d z
    a <- projectAttention ops Query wq p
    b <- projectAttention ops Key wk p
    v <- projectAttention ops Value wv p
    (qn,kn) <- case norms of
        Nothing -> return (a,b)
        Just (nw,kw) -> do
            qa <- normalizeHead ops h nw a
            ka <- normalizeHead ops kh kw b
            return (qa,ka)
    qr <- rotateAttention ops h qn
    kr <- rotateAttention ops kh kn
    y <- attendPrefix ops qr kr v
    p2 <- prepareAttention ops q y
    o <- projectAttention ops Output wo p2
    residualAttention ops x o
