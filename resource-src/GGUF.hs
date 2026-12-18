module GGUF (GGUFHeader(..), readHeader, inspectHeader) where
import GGUF.Reader
import GGUF.Types
import Control.Monad (unless)

-- Reads exactly 24 bytes on success, leaving the cursor at metadata.
-- Counts are descriptive only: no allocation or body validation here.
readHeader :: Reader -> IO GGUFHeader
readHeader r = do
    magic <- readBytes r 4
    unless (magic == [71,71,85,70]) (ioError (userError "GGUF: invalid magic"))
    version <- readU32 r
    unless (version == 3) (ioError (userError ("GGUF: unsupported little-endian version " ++ show version)))
    tensors <- readU64 r
    metadata <- readU64 r
    return (GGUFHeader version tensors metadata)

inspectHeader :: FilePath -> IO (GGUFHeader, Integer)
inspectHeader path = withReader path $ \r -> do
    h <- readHeader r
    return (h, fileSize r)
