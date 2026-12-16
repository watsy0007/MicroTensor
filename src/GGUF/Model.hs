module GGUF.Model (ModelDescriptor, modelHeader, modelFileBytes, modelMetadata, modelTensorInfoOffset, modelLayout, readModel, inspectModel, lookupMetadata, lookupTensor, typeStats) where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import GGUF.Layout
import GGUF.Tensor (GGMLType, tensorName, tensorType)
import Data.IORef
import Data.List (sortBy, groupBy)

data ModelDescriptor = ModelDescriptor
    { modelHeader :: GGUFHeader
    , modelFileBytes :: Integer
    , modelMetadata :: [MetadataEntry]
    , modelTensorInfoOffset :: Integer
    , modelLayout :: Layout
    } deriving (Eq, Show)

-- A descriptor is a snapshot, not a file handle or mapping capability.
readModel :: Reader -> IO ModelDescriptor
readModel r = do
    h <- readHeader r
    acc <- newIORef []
    (start,l) <- readLayoutBody r h $ \e -> readIORef acc >>= writeIORef acc . (e:)
    es <- reverse <$> readIORef acc
    let keys = sortBy compare [k | MetadataEntry k _ _ <- es]
    unique keys
    return (ModelDescriptor h (fileSize r) es start l)
  where
    unique (a:b:xs) = if a == b then ioError (userError ("GGUF model: duplicate metadata: " ++ a)) else unique (b:xs)
    unique _ = return ()

inspectModel :: ReaderMode -> FilePath -> IO ModelDescriptor
inspectModel mode path = withReaderMode mode path readModel

lookupMetadata :: String -> ModelDescriptor -> Maybe MetadataEntry
lookupMetadata key m = case [e | e@(MetadataEntry k _ _) <- modelMetadata m, k == key] of
    e:_ -> Just e
    [] -> Nothing

lookupTensor :: String -> ModelDescriptor -> Maybe TensorRange
lookupTensor key m = case [r | r <- ranges (modelLayout m), tensorName (rangeTensor r) == key] of
    r:_ -> Just r
    [] -> Nothing

typeStats :: ModelDescriptor -> [(GGMLType, Int, Integer)]
typeStats m = map summarize groups
  where
    ty = tensorType . rangeTensor
    groups = groupBy (\a b -> ty a == ty b) (sortBy (\a b -> compare (show (ty a)) (show (ty b))) (ranges (modelLayout m)))
    summarize rs@(r:_) = (ty r, length rs, sum (map rangeBytes rs))
    summarize [] = error "empty type group"
