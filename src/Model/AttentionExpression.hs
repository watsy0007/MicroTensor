module Model.AttentionExpression (AttentionOps(..), expressAttention) where

-- Preparation and prefix update remain explicit until scheduling and state
-- dependencies are represented by the model compiler.
data AttentionOps m v w = AttentionOps
    { normalizeAttention :: w -> v -> m v
    , prepareAttention :: Integer -> v -> m ()
    , projectAttention :: String -> w -> v -> m v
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
    prepareAttention ops d z
    a <- projectAttention ops "attn_q" wq z
    b <- projectAttention ops "attn_k" wk z
    v <- projectAttention ops "attn_v" wv z
    (qn,kn) <- case norms of
        Nothing -> return (a,b)
        Just (nw,kw) -> do
            qa <- normalizeHead ops h nw a
            ka <- normalizeHead ops kh kw b
            return (qa,ka)
    qr <- rotateAttention ops h qn
    kr <- rotateAttention ops kh kn
    y <- attendPrefix ops qr kr v
    prepareAttention ops q y
    o <- projectAttention ops "attn_output" wo y
    residualAttention ops x o
