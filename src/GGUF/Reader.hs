module GGUF.Reader
    ( Reader, withReader, position, fileSize
    , readU8, readU16, readU32, readU64, readBytes, skipBytes ) where

import System.IO (Handle, openBinaryFile, IOMode(ReadMode), hClose, hFileSize, hGetBuf, hSeek, SeekMode(RelativeSeek))
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Word (Word8, Word16, Word32, Word64)
import Foreign.Ptr (Ptr, plusPtr)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.Storable (peekByteOff)
import Data.List (foldl')

data Reader = Reader Handle Integer (IORef Integer) (Ptr Word8)

withReader :: FilePath -> (Reader -> IO a) -> IO a
withReader path action = bracket (openBinaryFile path ReadMode) hClose $ \h -> do
    size <- hFileSize h
    pos <- newIORef 0
    bracket (mallocBytes 8) free $ \p -> action (Reader h size pos p)

position :: Reader -> IO Integer
position (Reader _ _ pos _) = readIORef pos

fileSize :: Reader -> Integer
fileSize (Reader _ size _ _) = size

-- A failed read is terminal for this reader. Use only within withReader,
-- sequentially, and do not catch a read failure and resume parsing.
readInto :: Reader -> Ptr Word8 -> Int -> IO ()
readInto (Reader h size pos _) p n = do
    off <- readIORef pos
    unless (n >= 0 && toInteger n <= size - off) (ioError (userError ("GGUF: read out of bounds at " ++ show off)))
    let loop k = if k == n then return () else do
            got <- hGetBuf h (p `plusPtr` k) (n-k)
            unless (got > 0) (ioError (userError ("GGUF: truncated read at " ++ show (off + toInteger k))))
            loop (k+got)
    loop 0
    writeIORef pos (off + toInteger n)

-- Deliberately bounded: metadata strings need their own policy in M4.1.2.
readBytes :: Reader -> Int -> IO [Word8]
readBytes r@(Reader _ _ _ p) n = do
    unless (n >= 0 && n <= 8) (ioError (userError "GGUF: small read must be 0..8 bytes"))
    readInto r p n
    mapM (peekByteOff p) [0..n-1]

readLE :: Reader -> Int -> IO Integer
readLE r n = do
    bs <- readBytes r n
    return (foldl' (\a b -> a*256 + toInteger b) 0 (reverse bs))

readU8 :: Reader -> IO Word8
readU8 r = fmap fromInteger (readLE r 1)
readU16 :: Reader -> IO Word16
readU16 r = fmap fromInteger (readLE r 2)
readU32 :: Reader -> IO Word32
readU32 r = fmap fromInteger (readLE r 4)
readU64 :: Reader -> IO Word64
readU64 r = fmap fromInteger (readLE r 8)

-- Bounds checked seek; the reader is sequential and owns its handle.
skipBytes :: Reader -> Integer -> IO ()
skipBytes (Reader h size pos _) n = do
    off <- readIORef pos
    unless (n >= 0 && n <= size - off) (ioError (userError "GGUF: skip out of bounds"))
    hSeek h RelativeSeek n
    writeIORef pos (off+n)
