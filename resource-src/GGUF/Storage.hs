module GGUF.Storage
    ( StorageLayout, storageLayout, storageType, rowWidth, rowCount
    , blockElements, blockBytes, blocksPerRow, rowBytes, storageBytes
    , StorageView, openStorageView, viewLayout
    , withStorageBytes, withRowBytes, withBlockBytes
    ) where
import GGUF.Tensor (GGMLType, TensorInfo(..), BlockLayout(..), blockLayout)
import GGUF.Layout (TensorRange(..))
import GGUF.Mapped
    ( MappedModel, ResolvedTensor
    , resolveTensor, resolvedRange, withResolvedTensor
    )
import Data.Word (Word8)
import Foreign.Ptr (Ptr, plusPtr)

data StorageLayout = StorageLayout GGMLType Integer Integer Integer Integer
    deriving (Eq, Show)
storageType :: StorageLayout -> GGMLType
storageType (StorageLayout t _ _ _ _) = t
rowWidth, rowCount, blockElements, blockBytes :: StorageLayout -> Integer
rowWidth (StorageLayout _ w _ _ _) = w
rowCount (StorageLayout _ _ r _ _) = r
blockElements (StorageLayout _ _ _ n _) = n
blockBytes (StorageLayout _ _ _ _ b) = b
blocksPerRow, rowBytes, storageBytes :: StorageLayout -> Integer
blocksPerRow l = rowWidth l `div` blockElements l
rowBytes l = blocksPerRow l * blockBytes l
storageBytes l = rowBytes l * rowCount l

storageLayout :: TensorInfo -> Maybe StorageLayout
storageLayout t = case (tensorShape t, blockLayout (tensorType t)) of
    (d:ds, Just (BlockLayout n b))
        | all (>0) (d:ds) && length ds <= 3 && toInteger d `mod` n == 0 ->
            Just (StorageLayout (tensorType t) (toInteger d) (product (map toInteger ds)) n b)
    _ -> Nothing

-- No raw pointer is retained. Each borrow rechecks mapping liveness.
data StorageView = StorageView ResolvedTensor StorageLayout
viewLayout :: StorageView -> StorageLayout
viewLayout (StorageView _ l) = l

invalid :: String -> IO a
invalid s = ioError (userError ("GGUF storage: " ++ s))

openStorageView :: MappedModel -> String -> IO StorageView
openStorageView m name = do
    resolved <- resolveTensor m name
    let r = resolvedRange resolved
    case storageLayout (rangeTensor r) of
        Just l | storageBytes l == rangeBytes r ->
            return (StorageView resolved l)
        _ -> invalid "invalid layout"

-- Pointers are read-only, borrowed, single-threaded and callback-scoped.
withStorageBytes :: StorageView -> (Integer -> Ptr Word8 -> IO a) -> IO a
withStorageBytes (StorageView resolved l) action =
    withResolvedTensor resolved $ \_ p ->
        action (storageBytes l) p

withRowBytes :: StorageView -> Integer -> (Integer -> Ptr Word8 -> IO a) -> IO a
withRowBytes v row action
    | row < 0 || row >= rowCount l = invalid "row out of bounds"
    | otherwise = withStorageBytes v $ \_ p ->
        action (rowBytes l) (p `plusPtr` fromInteger (row * rowBytes l))
  where l = viewLayout v

withBlockBytes :: StorageView -> Integer -> Integer -> (Integer -> Ptr Word8 -> IO a) -> IO a
withBlockBytes v row block action
    | block < 0 || block >= blocksPerRow l = invalid "block out of bounds"
    | otherwise = withRowBytes v row $ \_ p ->
        action (blockBytes l) (p `plusPtr` fromInteger (block * blockBytes l))
  where l = viewLayout v
