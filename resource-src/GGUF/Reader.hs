module GGUF.Reader
    ( Reader, ReaderMode(..), withReader, withReaderMode, withMappedReader, position, fileSize
    , readU8, readU16, readU32, readU64, readBytes, skipBytes, skipStringArray ) where

import System.IO (Handle, openBinaryFile, IOMode(ReadMode), hClose, hFileSize, hGetBuf, hSeek, SeekMode(AbsoluteSeek))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Word (Word8, Word16, Word32, Word64)
import Foreign.Ptr (Ptr, plusPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.Storable (peekByteOff)
import Data.Bits (shiftL, (.|.))
import GGUF.Native (scanWindow)
import Data.List (foldl')

data ReaderMode = Reference | FixedWidth | Buffered | Native deriving (Eq, Show)
-- Window start and valid byte count; logical cursor is independent of Handle.
data Reader = Reader (Maybe Handle) Integer (IORef Integer) (Ptr Word8) ReaderMode (IORef (Integer, Int))

isBuffered :: ReaderMode -> Bool
isBuffered mode = mode == Buffered || mode == Native

withReader :: FilePath -> (Reader -> IO a) -> IO a
withReader = withReaderMode Buffered

withReaderMode :: ReaderMode -> FilePath -> (Reader -> IO a) -> IO a
withReaderMode mode path action = bracket (openBinaryFile path ReadMode) hClose $ \h -> do
    size <- hFileSize h
    pos <- newIORef 0
    win <- newIORef (0,0)
    bracket (mallocBytes (if isBuffered mode then 65536 else 8)) free $ \p -> action (Reader (Just h) size pos p mode win)

-- Borrowed mapping: caller owns its lifetime; never let Reader escape.
withMappedReader :: Ptr Word8 -> Integer -> (Reader -> IO a) -> IO a
withMappedReader p size action = do
    pos <- newIORef 0
    win <- newIORef (0,0)
    action (Reader Nothing size pos p Native win)

position :: Reader -> IO Integer
position (Reader _ _ pos _ _ _) = readIORef pos

fileSize :: Reader -> Integer
fileSize (Reader _ size _ _ _ _) = size

-- A failed operation is terminal. Pointer is valid only until the next read.
takeSmall :: Reader -> Int -> IO (Ptr Word8)
takeSmall (Reader Nothing size pos p _ win) n = do
    off <- readIORef pos
    unless (n >= 0 && n <= 8 && toInteger n <= size-off) (ioError (userError "GGUF: mapped read out of bounds"))
    writeIORef win (off,fromInteger (min 65536 (size-off)))
    writeIORef pos (off+toInteger n)
    return (p `plusPtr` fromInteger off)
takeSmall (Reader (Just h) size pos p mode win) n = do
    off <- readIORef pos
    unless (n >= 0 && n <= 8 && toInteger n <= size-off) (ioError (userError "GGUF: small read out of bounds"))
    (start, valid) <- readIORef win
    let delta = off-start
    q <- if n == 0 then return p else
        if isBuffered mode && delta >= 0 && delta + toInteger n <= toInteger valid
        then return (p `plusPtr` fromInteger delta)
        else do
            let wanted = if isBuffered mode then fromInteger (min 65536 (size-off)) else n
            if isBuffered mode then hSeek h AbsoluteSeek off else return ()
            let loop k = if k == wanted then return () else do
                    got <- hGetBuf h (p `plusPtr` k) (wanted-k)
                    unless (got > 0) (ioError (userError "GGUF: truncated read"))
                    loop (k+got)
            loop 0
            writeIORef win (off,wanted)
            return p
    writeIORef pos (off+toInteger n)
    return q

readBytes :: Reader -> Int -> IO [Word8]
readBytes r n = do
    p <- takeSmall r n
    mapM (peekByteOff p) [0..n-1]

readLE :: Reader -> Int -> IO Word64
readLE r@(Reader _ _ _ _ mode _) n
    | mode == Reference = do
        bs <- readBytes r n
        return (fromInteger (foldl' (\a b -> a*256 + toInteger b) 0 (reverse bs)))
    | otherwise = do
        p <- takeSmall r n
        let loop i a = if i == n then return a else do
                b <- peekByteOff p i :: IO Word8
                let v = a .|. (fromIntegral b `shiftL` (8*i))
                v `seq` loop (i+1) v
        loop 0 0

readU8 :: Reader -> IO Word8
readU8 r = fmap fromIntegral (readLE r 1)
readU16 :: Reader -> IO Word16
readU16 r = fmap fromIntegral (readLE r 2)
readU32 :: Reader -> IO Word32
readU32 r = fmap fromIntegral (readLE r 4)
readU64 :: Reader -> IO Word64
readU64 r = readLE r 8

skipBytes :: Reader -> Integer -> IO ()
skipBytes (Reader h size pos _ mode _) n = do
    off <- readIORef pos
    unless (n >= 0 && n <= size-off) (ioError (userError "GGUF: skip out of bounds"))
    -- Non-buffered modes retain physical seek; buffered mode defers it.
    case h of
        Just handle | not (isBuffered mode) -> hSeek handle AbsoluteSeek (off+n)
        _ -> return ()
    writeIORef pos (off+n)

-- Only complete strings are committed by the native window scanner.
-- A boundary string falls back to the bounded scalar reader, guaranteeing progress.
skipStringArray :: Reader -> Integer -> IO ()
skipStringArray r@(Reader _ size pos p mode win) count = do
    off <- position r
    unless (count >= 0 && count*8 <= size-off)
        (ioError (userError "GGUF: string array exceeds remaining file"))
    loop count
  where
    one = do
        n <- readU64 r
        skipBytes r (toInteger n)
    loop 0 = return ()
    loop n | mode /= Native = one >> loop (n-1)
    loop n = do
        off <- position r
        -- Ensure a full prefix is available, refilling at the logical cursor if needed.
        q <- takeSmall r 8
        (start, valid) <- readIORef win
        let available = toInteger valid - (off-start)
        writeIORef pos off
        result <- scanWindow q (fromInteger available) (fromInteger (min n 8192))
        unless (result >= 0) (ioError (userError "GGUF: native scanner failed"))
        let scanned = toInteger result `div` 4294967296
            consumed = toInteger result `mod` 4294967296
        unless (scanned <= n && consumed <= available && consumed >= scanned*8 && (scanned /= 0 || consumed == 0))
            (ioError (userError "GGUF: invalid native scanner result"))
        if scanned == 0 then one >> loop (n-1)
        else do
            writeIORef pos (off+consumed)
            loop (n-scanned)
