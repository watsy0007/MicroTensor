module Runtime.Session (DecoderSession, withDecoderState, withProfiledDecoderState, decoderProfile, decoderCapacity, decoderPosition, resetDecoder, decodeToken, prefill) where
import Data.IORef
import Control.Exception (bracket)
import Control.Monad (unless, forM_)
-- Single-threaded scoped session. Trace buffers are borrowed, not snapshots.
-- Nothing means busy, failed, or closed; only successful steps commit position.
data DecoderSession = DecoderSession Integer Integer (IORef (Maybe Integer)) (Integer -> Integer -> IO ()) (IO [(String,Integer)])

decoderCapacity :: DecoderSession -> Integer
decoderCapacity (DecoderSession cap _ _ _ _) = cap

decoderPosition :: DecoderSession -> IO Integer
decoderPosition (DecoderSession _ _ state _ _) = do
    p <- readIORef state
    case p of
        Just n -> return n
        Nothing -> ioError (userError "decoder unavailable")

resetDecoder :: DecoderSession -> IO ()
resetDecoder session@(DecoderSession _ _ state _ _) = do
    _ <- decoderPosition session
    writeIORef state (Just 0)

decodeToken :: DecoderSession -> Integer -> IO ()
decodeToken session@(DecoderSession cap vocab state step _) token = do
    pos <- decoderPosition session
    unless (token >= 0 && token < vocab) (ioError (userError "invalid token"))
    unless (pos < cap) (ioError (userError "decoder capacity exceeded"))
    writeIORef state Nothing
    step pos token
    writeIORef state (Just (pos+1))

-- Validate the entire batch before touching the KV cache.
prefill :: DecoderSession -> [Integer] -> IO ()
prefill session@(DecoderSession cap vocab _ _ _) tokens = do
    pos <- decoderPosition session
    unless (all (\token -> token >= 0 && token < vocab) tokens)
        (ioError (userError "invalid token"))
    unless (toInteger (length tokens) <= cap - pos)
        (ioError (userError "decoder capacity exceeded"))
    forM_ tokens (decodeToken session)

withDecoderState :: Integer -> Integer -> (Integer -> Integer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withDecoderState cap vocab step =
    withProfiledDecoderState cap vocab step (return [])

decoderProfile :: DecoderSession -> IO [(String,Integer)]
decoderProfile session@(DecoderSession _ _ _ _ snapshot) = do
    _ <- decoderPosition session
    snapshot

withProfiledDecoderState :: Integer -> Integer -> (Integer -> Integer -> IO ()) -> IO [(String,Integer)] -> (DecoderSession -> IO a) -> IO a
withProfiledDecoderState cap vocab step snapshot action =
    bracket (newIORef (Just 0)) (\state -> writeIORef state Nothing) $ \state ->
        action (DecoderSession cap vocab state step snapshot)
