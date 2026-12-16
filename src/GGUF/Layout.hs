module GGUF.Layout where
import GGUF
import GGUF.Reader
import GGUF.Metadata
import GGUF.Tensor (TensorInfo(..), tensorBytes, scanTensors)
import Data.IORef
import Data.List (sortBy)
import Control.Monad (unless)

data TensorRange = TensorRange { rangeTensor :: TensorInfo, rangeStart :: Integer, rangeBytes :: Integer } deriving (Eq, Show)
data Layout = Layout { alignment :: Integer, descriptorEnd :: Integer, dataStart :: Integer, ranges :: [TensorRange], payloadBytes :: Integer, gapBytes :: Integer, trailingBytes :: Integer } deriving (Eq, Show)

failLayout :: String -> IO a
failLayout s = ioError (userError ("GGUF layout: " ++ s))

alignUp :: Integer -> Integer -> Integer
alignUp x a = ((x+a-1) `div` a)*a

validateLayout :: Integer -> Integer -> Integer -> [TensorInfo] -> IO Layout
validateLayout a end size ts = do
    unless (a > 0 && a `mod` 8 == 0) (failLayout "invalid alignment")
    let base = alignUp end a
    unless (end >= 24 && base <= size) (failLayout "data start outside file")
    unique (sortBy (\x y -> compare (tensorName x) (tensorName y)) ts)
    rs <- mapM (makeRange base) ts
    let ordered = sortBy (\x y -> compare (rangeStart x) (rangeStart y)) rs
    (lastEnd,gaps,total) <- walk base 0 0 ordered
    return (Layout a end base ordered total gaps (size-lastEnd))
  where
    unique (x:y:xs) = do
        unless (tensorName x /= tensorName y) (failLayout ("duplicate tensor: " ++ tensorName x))
        unique (y:xs)
    unique _ = return ()
    makeRange base t = do
        let off = toInteger (tensorOffset t); start = base+off
        unless (off `mod` a == 0) (failLayout ("unaligned tensor: " ++ tensorName t))
        case tensorBytes t of
            Nothing -> failLayout ("unknown or invalid storage layout: " ++ tensorName t)
            Just n -> do
                unless (n > 0 && start+n <= size) (failLayout ("tensor outside file: " ++ tensorName t))
                return (TensorRange t start n)
    walk prev gaps total [] = return (prev,gaps,total)
    walk prev gaps total (r:rs) = do
        unless (rangeStart r >= prev) (failLayout ("overlapping tensor: " ++ tensorName (rangeTensor r)))
        let next = rangeStart r + rangeBytes r
            g = gaps + rangeStart r - prev
            t = total + rangeBytes r
        next `seq` g `seq` t `seq` walk next g t rs

readLayout :: Reader -> IO Layout
readLayout r = do
    h <- readHeader r
    (_, l) <- readLayoutBody r h (\_ -> return ())
    return l

-- Reader must be positioned immediately after the header.
readLayoutBody :: Reader -> GGUFHeader -> (MetadataEntry -> IO ()) -> IO (Integer, Layout)
readLayoutBody r h emit = do
    ar <- newIORef Nothing
    scanMetadata r (metadataCount h) $ \e@(MetadataEntry k ty v) -> do
        emit e
        if k /= "general.alignment" then return () else do
            old <- readIORef ar
            case (old,ty,v) of
                (Nothing,U32,VUnsigned n) -> writeIORef ar (Just (toInteger n))
                _ -> failLayout "duplicate or invalid general.alignment"
    a <- maybe 32 id <$> readIORef ar
    start <- position r
    acc <- newIORef []
    scanTensors r (tensorCount h) $ \t -> readIORef acc >>= writeIORef acc . (t:)
    end <- position r
    ts <- readIORef acc
    l <- validateLayout a end (fileSize r) ts
    return (start,l)
