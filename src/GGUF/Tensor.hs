-- | GGML storage types and tensor metadata; format recognition does not imply executable kernel support.
module GGUF.Tensor where
import GGUF.Reader
import GGUF.Metadata (lengthPrefix, readStringN)
import Data.Word
import Control.Monad (unless, replicateM)

data GGMLType = F32 | F16 | Q4_0 | Q4_1 | Q5_0 | Q5_1 | Q8_0 | Q8_1 | Q2_K | Q3_K | Q4_K | Q5_K | Q6_K | Q8_K | I8 | I16 | I32 | I64 | F64 | BF16 | Unknown Word32 deriving (Eq, Show)
data BlockLayout = BlockLayout Integer Integer deriving (Eq, Show)
data TensorInfo = TensorInfo { tensorName :: String, tensorShape :: [Word64], tensorType :: GGMLType, tensorOffset :: Word64 } deriving (Eq, Show)

decodeType :: Word32 -> GGMLType
decodeType n = case n of
    0 -> F32; 1 -> F16; 2 -> Q4_0; 3 -> Q4_1
    6 -> Q5_0; 7 -> Q5_1; 8 -> Q8_0; 9 -> Q8_1
    10 -> Q2_K; 11 -> Q3_K; 12 -> Q4_K; 13 -> Q5_K; 14 -> Q6_K; 15 -> Q8_K
    24 -> I8; 25 -> I16; 26 -> I32; 27 -> I64; 28 -> F64; 30 -> BF16
    _ -> Unknown n

blockLayout :: GGMLType -> Maybe BlockLayout
blockLayout t = case t of
    F32 -> b 1 4; F16 -> b 1 2; BF16 -> b 1 2
    I8 -> b 1 1; I16 -> b 1 2; I32 -> b 1 4; I64 -> b 1 8; F64 -> b 1 8
    Q4_0 -> b 32 18; Q4_1 -> b 32 20; Q5_0 -> b 32 22; Q5_1 -> b 32 24
    Q8_0 -> b 32 34; Q8_1 -> b 32 36
    Q2_K -> b 256 84; Q3_K -> b 256 110; Q4_K -> b 256 144
    Q5_K -> b 256 176; Q6_K -> b 256 210; Q8_K -> b 256 292
    Unknown _ -> Nothing
  where b n s = Just (BlockLayout n s)

-- GGML ne[0] is the contiguous dimension; blocks cannot span rows.
tensorBytes :: TensorInfo -> Maybe Integer
tensorBytes t = case (tensorShape t, blockLayout (tensorType t)) of
    (d:ds, Just (BlockLayout n s))
        | all (>0) (d:ds) && toInteger d `mod` n == 0 -> Just ((toInteger d `div` n) * s * product (map toInteger ds))
    _ -> Nothing

bad :: String -> IO a
bad s = ioError (userError ("GGUF tensor: " ++ s))

readTensor :: Reader -> IO TensorInfo
readTensor r = do
    n <- lengthPrefix r
    unless (n > 0 && n <= 64) (bad "invalid tensor name length")
    name <- readStringN r n
    unless (notElem '\0' name) (bad "NUL in tensor name")
    rank <- readU32 r
    unless (rank >= 1 && rank <= 4) (bad "invalid rank")
    dims <- replicateM (fromIntegral rank) (readU64 r)
    unless (all (>0) dims) (bad "zero dimension")
    ty <- decodeType <$> readU32 r
    off <- readU64 r
    let t = TensorInfo name dims ty off
    case blockLayout ty of
        Nothing -> return t
        Just _ -> case tensorBytes t of
            Nothing -> bad "invalid block row width"
            Just _ -> return t

scanTensors :: Reader -> Word64 -> (TensorInfo -> IO ()) -> IO ()
scanTensors r count emit = do
    p <- position r
    unless (toInteger count * 33 <= fileSize r-p) (bad "descriptor count exceeds remaining file")
    let loop n = if n == 0 then return () else (readTensor r >>= emit) >> loop (n-1)
    loop count
