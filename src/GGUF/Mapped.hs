{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Mapped
    ( MappedModel, mappedDescriptor, withMappedModel, withMappingFile
    , ResolvedTensor, resolveTensor, resolvedRange
    , withResolvedTensor
    , withTensorView, tensorChecksum, withMetadataArray
    ) where
import GGUF.Reader
import GGUF.Metadata
import GGUF.Model
import GGUF.Layout
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.Int (Int64)
import Data.Word (Word8, Word64)
import Foreign.Ptr (Ptr, nullPtr, plusPtr)
import Foreign.C.Types (CInt)
import Foreign.C.String (CString, withCString)
import Data.IORef

foreign import ccall "mt_gguf_map_open" openMap :: CString -> IO (Ptr ())
foreign import ccall "mt_gguf_map_size" mapSize :: Ptr () -> IO Int64
foreign import ccall "mt_gguf_map_data" mapData :: Ptr () -> IO (Ptr Word8)
foreign import ccall "mt_gguf_map_close" closeMap :: Ptr () -> IO ()
foreign import ccall "mt_gguf_map_checksum" checksum :: Ptr Word8 -> Int64 -> IO Word64

foreign import ccall "mt_gguf_map_fd" mapFD :: Ptr () -> IO CInt

data MappedModel = MappedModel ModelDescriptor (Ptr Word8) (IORef Bool) (Ptr ())
mappedDescriptor :: MappedModel -> ModelDescriptor
mappedDescriptor (MappedModel m _ _ _) = m

-- Single-threaded scoped API. File must remain immutable throughout mapping.
withMappedModel :: FilePath -> (MappedModel -> IO a) -> IO a
withMappedModel path action = bracket acquire closeMap $ \h -> do
    n <- mapSize h
    p <- mapData h
    unless (n > 0 && toInteger n <= toInteger (maxBound :: Int)) (ioError (userError "GGUF: mapping too large"))
    m <- withMappedReader p (toInteger n) readModel
    bracket (newIORef True) (\live -> writeIORef live False) $ \live -> action (MappedModel m p live h)
  where
    acquire = withCString path $ \s -> do
        h <- openMap s
        if h == nullPtr then ioError (userError "GGUF: mmap open failed") else return h

-- Borrow the file descriptor and mapping base only during the callback.
withMappingFile :: MappedModel -> (CInt -> Int64 -> Ptr Word8 -> IO a) -> IO a
withMappingFile (MappedModel _ p live h) action = do
    active <- readIORef live
    unless active (ioError (userError "GGUF: mapping closed"))
    fd <- mapFD h
    n <- mapSize h
    action fd n p

-- An opaque capability binding a validated range to its mapping.
-- No independently supplied mapping or range is accepted on borrow.
data ResolvedTensor = ResolvedTensor MappedModel TensorRange

resolveTensor :: MappedModel -> String -> IO ResolvedTensor
resolveTensor model@(MappedModel m _ live _) name = do
    active <- readIORef live
    unless active (ioError (userError "GGUF: mapping closed"))
    case lookupTensor name m of
        Nothing -> ioError (userError ("GGUF: tensor not found: " ++ name))
        Just r -> return (ResolvedTensor model r)

resolvedRange :: ResolvedTensor -> TensorRange
resolvedRange (ResolvedTensor _ r) = r

-- Single-threaded, read-only, callback-scoped borrow.
withResolvedTensor :: ResolvedTensor -> (TensorRange -> Ptr Word8 -> IO a) -> IO a
withResolvedTensor (ResolvedTensor (MappedModel _ p live _) r) action = do
    active <- readIORef live
    unless active (ioError (userError "GGUF: mapping closed"))
    action r (p `plusPtr` fromInteger (rangeStart r))

-- Borrowed pointer: do not return, retain, mutate or use concurrently with close.
withTensorView :: MappedModel -> String -> (TensorRange -> Ptr Word8 -> IO a) -> IO a
withTensorView (MappedModel m p live _) name action = do
    active <- readIORef live
    unless active (ioError (userError "GGUF: mapping closed"))
    case lookupTensor name m of
        Nothing -> ioError (userError ("GGUF: tensor not found: " ++ name))
        Just r -> action r (p `plusPtr` fromInteger (rangeStart r))

tensorChecksum :: MappedModel -> String -> IO Word64
tensorChecksum m name = withTensorView m name $ \r p -> checksum p (fromInteger (rangeBytes r))

-- Borrow only a validated metadata array, within the mapping lifetime.
withMetadataArray :: MappedModel -> String -> MetadataType -> (Integer -> Integer -> Ptr Word8 -> IO a) -> IO a
withMetadataArray (MappedModel m p live _) key ty action = do
    active <- readIORef live
    unless active (ioError (userError "GGUF: mapping closed"))
    case lookupMetadata key m of
        Just (MetadataEntry _ _ (VArray et n off bytes)) | et == ty ->
            action n bytes (p `plusPtr` fromInteger off)
        _ -> ioError (userError ("GGUF: missing array " ++ key))
