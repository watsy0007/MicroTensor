module GGUF.Metadata where
import GGUF.Reader
import Data.Word
import Control.Monad (unless)
import Data.Char (chr)

data MetadataType = U8 | I8 | U16 | I16 | U32 | I32 | F32 | Boolean | Str | Arr | U64 | I64 | F64 deriving (Eq, Show, Enum, Bounded)
data MetadataValue = VUnsigned Word64 | VSigned Integer | VFloat Double | VBool Bool | VString String | VStringRef Integer Integer | VArray MetadataType Integer Integer Integer deriving (Eq, Show)
data MetadataEntry = MetadataEntry String MetadataType MetadataValue deriving (Eq, Show)

bad :: String -> IO a
bad s = ioError (userError ("GGUF metadata: " ++ s))
readType :: Reader -> IO MetadataType
readType r = do
    t <- readU32 r
    if t <= 12 then return (toEnum (fromIntegral t)) else bad "unknown type"

width :: MetadataType -> Integer
width t = case t of
    U8 -> 1; I8 -> 1; Boolean -> 1
    U16 -> 2; I16 -> 2
    U32 -> 4; I32 -> 4; F32 -> 4
    U64 -> 8; I64 -> 8; F64 -> 8
    _ -> 0

lengthPrefix :: Reader -> IO Integer
lengthPrefix r = do
    n <- fmap toInteger (readU64 r)
    p <- position r
    unless (n <= fileSize r-p) (bad "length exceeds remaining file")
    return n

-- Strict UTF-8 for materialized strings, rejecting overlong encodings and surrogates.
utf8 :: [Word8] -> IO String
utf8 [] = return []
utf8 (x:xs)
    | x < 128 = cons (fromIntegral x) xs
    | x >= 194 && x <= 223 = multi 1 (fromIntegral x-192) 128 xs
    | x >= 224 && x <= 239 = multi 2 (fromIntegral x-224) 2048 xs
    | x >= 240 && x <= 244 = multi 3 (fromIntegral x-240) 65536 xs
    | otherwise = bad "invalid UTF-8"
  where
    cons n rest = do
        tailStr <- utf8 rest
        return (chr n : tailStr)
    multi k a minimumValue rest = gather k a rest
      where
        gather 0 n ys = if n >= minimumValue && n <= 0x10ffff && not (n >= 0xd800 && n <= 0xdfff) then cons n ys else bad "invalid UTF-8 code point"
        gather j n (y:ys) | y >= 128 && y <= 191 = gather (j-1) (n*64+fromIntegral y-128) ys
        gather _ _ _ = bad "invalid UTF-8 continuation"

readStringN :: Reader -> Integer -> IO String
readStringN r n = bytes n [] >>= utf8 . reverse
  where
    bytes 0 acc = return acc
    bytes k acc = do
        let m = fromInteger (min 8 k)
        bs <- readBytes r m
        bytes (k-toInteger m) (reverse bs ++ acc)

signed :: Int -> Word64 -> Integer
signed bits w = let n = toInteger w; top = 2 ^ bits in if n >= top `div` 2 then n-top else n

-- IEEE-754 decoding without host-endian casts or compiler-specific primitives.
floatBits :: Int -> Int -> Integer -> Double
floatBits eb fb n =
    let base = 2 ^ fb; emax = 2 ^ eb - 1
        e = (n `div` base) `mod` (emax+1); f = n `mod` base
        bias = emax `div` 2
        v | e == emax = if f == 0 then 1/0 else 0/0
          | e == 0 = encodeFloat f (fromInteger (1-bias-toInteger fb))
          | otherwise = encodeFloat (base+f) (fromInteger (e-bias-toInteger fb))
    in if n >= base*(emax+1) then negate v else v

readBool :: Reader -> IO Bool
readBool r = do
    b <- readU8 r
    case b of 0 -> return False; 1 -> return True; _ -> bad "invalid bool"

readValue :: Reader -> MetadataType -> IO MetadataValue
readValue r t = case t of
    U8 -> VUnsigned . fromIntegral <$> readU8 r
    U16 -> VUnsigned . fromIntegral <$> readU16 r
    U32 -> VUnsigned . fromIntegral <$> readU32 r
    U64 -> VUnsigned <$> readU64 r
    I8 -> VSigned . signed 8 . fromIntegral <$> readU8 r
    I16 -> VSigned . signed 16 . fromIntegral <$> readU16 r
    I32 -> VSigned . signed 32 . fromIntegral <$> readU32 r
    I64 -> VSigned . signed 64 <$> readU64 r
    F32 -> VFloat . floatBits 8 23 . toInteger <$> readU32 r
    F64 -> VFloat . floatBits 11 52 . toInteger <$> readU64 r
    Boolean -> VBool <$> readBool r
    Str -> do
        n <- lengthPrefix r
        p <- position r
        if n <= 65536 then VString <$> readStringN r n else skipBytes r n >> return (VStringRef p n)
    Arr -> do
        et <- readType r
        unless (et /= Arr) (bad "nested array unsupported")
        n <- fmap toInteger (readU64 r)
        p <- position r
        let w = if et == Str then 8 else width et
        unless (n*w <= fileSize r-p) (bad "array exceeds remaining file")
        case et of
            Str -> repeatN n (lengthPrefix r >>= skipBytes r)
            Boolean -> repeatN n (readBool r >> return ())
            _ -> skipBytes r (n*w)
        end <- position r
        return (VArray et n p (end-p))

repeatN :: Integer -> IO () -> IO ()
repeatN n action = if n == 0 then return () else action >> repeatN (n-1) action

readEntry :: Reader -> IO MetadataEntry
readEntry r = do
    n <- lengthPrefix r
    unless (n > 0 && n <= 65535) (bad "invalid key length")
    key <- readStringN r n
    t <- readType r
    v <- readValue r t
    return (MetadataEntry key t v)

scanMetadata :: Reader -> Word64 -> (MetadataEntry -> IO ()) -> IO ()
scanMetadata r count emit = do
    p <- position r
    unless (toInteger count * 13 <= fileSize r-p) (bad "metadata count exceeds remaining file")
    repeatN (toInteger count) (readEntry r >>= emit)
