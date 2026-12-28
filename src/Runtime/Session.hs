-- | Decoder lifecycle, position tracking and prefill/decode contracts.
module Runtime.Session (DecoderSession, withDecoderState, withProfiledDecoderState, withBatchDecoderState, LogitsMode(..), selectLogits, PrefillRow(..), prefillChunks, selectiveBatch, prefillWith, decoderProfile, decoderCapacity, decoderPosition, resetDecoder, decodeToken, prefill) where
import Data.IORef
import Control.Exception (bracket)
import Control.Monad (unless, forM_)
-- Single-threaded scoped session. Trace buffers are borrowed, not snapshots.
-- Nothing means busy, failed, or closed; only successful steps commit position.
data LogitsMode = AllLogits | LastLogits deriving (Eq, Show)

data DecoderSession = DecoderSession Integer Integer (IORef (Maybe Integer)) (Integer -> Integer -> IO ()) (IO [(String,Integer)]) (LogitsMode -> Integer -> [Integer] -> IO ())

decoderCapacity :: DecoderSession -> Integer
decoderCapacity (DecoderSession cap _ _ _ _ _) = cap

decoderPosition :: DecoderSession -> IO Integer
decoderPosition (DecoderSession _ _ state _ _ _) = do
    p <- readIORef state
    case p of
        Just n -> return n
        Nothing -> ioError (userError "decoder unavailable")

resetDecoder :: DecoderSession -> IO ()
resetDecoder session@(DecoderSession _ _ state _ _ _) = do
    _ <- decoderPosition session
    writeIORef state (Just 0)

decodeToken :: DecoderSession -> Integer -> IO ()
decodeToken session@(DecoderSession cap vocab state step _ _) token = do
    pos <- decoderPosition session
    unless (token >= 0 && token < vocab) (ioError (userError "invalid token"))
    unless (pos < cap) (ioError (userError "decoder capacity exceeded"))
    writeIORef state Nothing
    step pos token
    writeIORef state (Just (pos+1))

-- Only the final token needs output in LastLogits mode.
selectLogits :: LogitsMode -> Bool -> Bool
selectLogits mode lastInRequest = mode == AllLogits || lastInRequest

-- Absolute position, token, borrowed slot and output selection. Slots are
-- reused only after the backend finishes the previous chunk.
data PrefillRow a = PrefillRow Integer Integer a Bool deriving (Eq,Show)

prefillChunks :: [a] -> ([PrefillRow a] -> IO ()) -> LogitsMode -> Integer -> [Integer] -> IO ()
prefillChunks slots run mode = go
  where
    width = length slots
    go _ [] = return ()
    go pos tokens
        | width == 0 = ioError (userError "prefill: no staging slots")
        | otherwise = do
            let (chunk,rest) = splitAt width tokens
                next = pos + toInteger (length chunk)
                row p t b = PrefillRow p t b (selectLogits mode (null rest && p == next-1))
            run (zipWith3 row [pos..] chunk slots)
            go next rest

selectiveBatch :: (Bool -> Integer -> Integer -> IO ()) -> LogitsMode -> Integer -> [Integer] -> IO ()
selectiveBatch step mode = go
  where
    go _ [] = return ()
    go p (t:ts) = do
        step (selectLogits mode (null ts)) p t
        go (p+1) ts

-- Validate the entire batch before touching the KV cache.
prefill :: DecoderSession -> [Integer] -> IO ()
prefill = prefillWith AllLogits

-- A nonempty batch commits once; any execution failure poisons the session.
-- Empty batches validate session availability but do not execute or emit.
prefillWith :: LogitsMode -> DecoderSession -> [Integer] -> IO ()
prefillWith mode session@(DecoderSession cap vocab state _ _ batch) tokens = do
    pos <- decoderPosition session
    unless (all (\token -> token >= 0 && token < vocab) tokens)
        (ioError (userError "invalid token"))
    unless (toInteger (length tokens) <= cap - pos)
        (ioError (userError "decoder capacity exceeded"))
    unless (null tokens) $ do
        writeIORef state Nothing
        batch mode pos tokens
        writeIORef state (Just (pos + toInteger (length tokens)))

withDecoderState :: Integer -> Integer -> (Integer -> Integer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withDecoderState cap vocab step =
    withProfiledDecoderState cap vocab step (return [])

decoderProfile :: DecoderSession -> IO [(String,Integer)]
decoderProfile session@(DecoderSession _ _ _ _ snapshot _) = do
    _ <- decoderPosition session
    snapshot

withProfiledDecoderState :: Integer -> Integer -> (Integer -> Integer -> IO ()) -> IO [(String,Integer)] -> (DecoderSession -> IO a) -> IO a
withProfiledDecoderState cap vocab step snapshot =
    withBatchDecoderState cap vocab step fallback snapshot
  where
    -- LastLogits is a minimum-output request: legacy steps may emit earlier rows.
    fallback _ pos tokens = forM_ (zip [pos..] tokens) (uncurry step)

withBatchDecoderState :: Integer -> Integer -> (Integer -> Integer -> IO ()) -> (LogitsMode -> Integer -> [Integer] -> IO ()) -> IO [(String,Integer)] -> (DecoderSession -> IO a) -> IO a
withBatchDecoderState cap vocab step batch snapshot action =
    bracket (newIORef (Just 0)) (\state -> writeIORef state Nothing) $ \state ->
        action (DecoderSession cap vocab state step snapshot batch)
