-- | Physical tensor storage layout, including quantized block geometry.
module Runtime.Storage (PhysicalLayout(..), storageType, rowWidth, rowCount, blockElements, blockBytes, blocksPerRow, rowBytes, storageBytes, floatLayout, validFloatCapacity) where
data PhysicalLayout t = StorageLayout t Integer Integer Integer Integer
    deriving (Eq, Show)
storageType :: PhysicalLayout t -> t
storageType (StorageLayout t _ _ _ _) = t
rowWidth, rowCount, blockElements, blockBytes :: PhysicalLayout t -> Integer
rowWidth (StorageLayout _ w _ _ _) = w
rowCount (StorageLayout _ _ r _ _) = r
blockElements (StorageLayout _ _ _ n _) = n
blockBytes (StorageLayout _ _ _ _ b) = b
blocksPerRow, rowBytes, storageBytes :: PhysicalLayout t -> Integer
blocksPerRow l = rowWidth l `div` blockElements l
rowBytes l = blocksPerRow l * blockBytes l
storageBytes l = rowBytes l * rowCount l

floatLayout :: Integer -> Integer -> Maybe (PhysicalLayout ())
floatLayout w r | w > 0 && r > 0 = Just (StorageLayout () w r 1 4)
                | otherwise = Nothing

validFloatCapacity :: Integer -> Bool
validFloatCapacity n = n > 0 && n*4 <= toInteger (maxBound :: Int)
