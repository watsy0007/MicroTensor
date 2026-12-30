{-# LANGUAGE ForeignFunctionInterface #-}
module Runtime.Generation (generate) where
import GGUF.Architecture (readSpec, context, vocabulary)
import GGUF.Mapped
import GGUF.Metadata (MetadataEntry(..), MetadataValue(..))
import GGUF.Model (lookupMetadata)
import Runtime.Session
import Control.Monad (unless)
import Data.IORef
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
foreign import ccall "mt_greedy_token" greedy :: Ptr Float -> Int64 -> IO Int64
bad :: String -> IO a
bad = ioError . userError

generate :: (MappedModel -> Integer -> (Integer -> Ptr Float -> IO ()) -> (DecoderSession -> IO ()) -> IO ()) -> MappedModel -> [Integer] -> Integer -> (Integer -> IO ()) -> (String -> IO ()) -> IO ()
generate prepare m tokens steps output status = do
    let desc = mappedDescriptor m

    spec <- readSpec desc

    let chars = case lookupMetadata "tokenizer.ggml.model" desc of
            Just (MetadataEntry _ _ (VString "microtensor-char")) -> True
            _ -> False
    eos <- case lookupMetadata "tokenizer.ggml.eos_token_id" desc of
        Just (MetadataEntry _ _ (VUnsigned n)) ->
            return (Just (toInteger n))
        Nothing | chars -> return Nothing
        _ -> bad "missing unsigned EOS token metadata"

    let vocab = vocabulary spec
        requested = toInteger (length tokens) + max 0 (steps-1)
        cap = if chars then min requested (context spec) else requested

    unless
        ( maybe True (<vocab) eos
        && all (\t -> t >= 0 && t < vocab) tokens
        && cap <= context spec && toInteger (length tokens) <= cap
        && not (null tokens)
        )
        (bad "invalid token or context capacity")

    next <- newIORef Nothing

    let emit n p = do
            unless (n == vocab && n <= toInteger (maxBound :: Int64))
                (bad "invalid logits size")
            t <- greedy p (fromInteger n)
            unless (t >= 0) (bad "nonfinite or empty logits")
            writeIORef next (Just (toInteger t))

        -- Only a character model generating past its context needs history.
        -- Rebuild each shifted window at position zero, as during training.
        advance session [] t = decodeToken session t >> return []
        advance session history t
            | toInteger (length history) < cap = decodeToken session t >> return (history ++ [t])
            | otherwise = do
                let window = tail history ++ [t]
                resetDecoder session
                prefillWith LastLogits session window
                return window

        loop session history remaining =
            if remaining == 0
                then status "stop=length"
                else do
                    v <- readIORef next
                    t <- maybe (bad "missing logits") return v

                    if Just t == eos
                        then status "stop=eos"
                        else do
                            output t

                            if remaining == 1
                                then status "stop=length"
                                else do
                                    writeIORef next Nothing
                                    window <- advance session history t
                                    loop session window (remaining-1)

    prepare m cap emit $ \session -> do
        prefillWith LastLogits session tokens
        loop session (if requested > cap then tokens else []) steps
