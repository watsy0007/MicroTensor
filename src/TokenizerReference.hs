module TokenizerReference (Tokenizer, loadTokenizer, encode, piece, vocabularySize) where
import Data.Char (chr, ord)
import Data.List (foldl', sortBy)
import System.IO (openBinaryFile, IOMode(ReadMode), hGetBuf, hClose, hFileSize)
import Data.Word (Word8, Word32)
import Data.Bits (shiftL, shiftR, (.&.), (.|.))
import Foreign.Marshal.Array (peekArray)
import Foreign.Marshal.Alloc (mallocBytes, free)
import Foreign.Storable (peekByteOff)
import Foreign.Ptr (Ptr, plusPtr)
import Control.Exception (bracket)
import Control.Monad (unless)

data Tree k v = Empty | Node k v (Tree k v) (Tree k v)
build [] = Empty
build xs = let (ls,(k,v):rs) = splitAt (length xs `div` 2) xs in Node k v (build ls) (build rs)
find _ Empty = Nothing
find k (Node x v l r) = case compare k x of LT -> find k l; GT -> find k r; EQ -> Just v
at a i = case find i a of Just v -> v; Nothing -> error "invalid token index"
data Tokenizer = Tok Int (Tree Int (Float,String)) (Tree String Int)
vocabularySize (Tok n _ _) = n
-- All offsets are checked before reading. No unaligned Word32 loads.
wordAt :: Ptr Word8 -> Int -> IO Word32
wordAt p off = do
    a <- peekByteOff p off :: IO Word8
    b <- peekByteOff p (off+1) :: IO Word8
    c <- peekByteOff p (off+2) :: IO Word8
    d <- peekByteOff p (off+3) :: IO Word8
    return (byte a .|. shiftL (byte b) 8 .|.
            shiftL (byte c) 16 .|. shiftL (byte d) 24)
  where byte x = fromIntegral x :: Word32

-- The significand fits exactly in Float. Keep encodeFloat for exact
-- normal/subnormal scaling, but avoid arbitrary-precision field arithmetic.
float :: Word32 -> Float
float w =
    let e = fromIntegral ((shiftR w 23) .&. 255) :: Int
        m = w .&. 8388607
        significand = if e == 0 then m else m + 8388608
        exponent = if e == 0 then -149 else e - 150
        value = encodeFloat (toInteger significand) exponent :: Float
    in if e == 255 then error "nonfinite tokenizer score"
       else if w .&. 2147483648 /= 0 then negate value else value
loadTokenizer :: FilePath -> Int -> IO Tokenizer
loadTokenizer path n = bracket (openBinaryFile path ReadMode) hClose $ \h -> do
    unless (n>=259) (error "invalid vocabulary size")
    size <- hFileSize h
    -- Check before converting to Int or allocating the native buffer.
    unless (size>=4 && size<=toInteger (maxBound :: Int) &&
            toInteger n <= (size-4) `div` 8) (error "invalid tokenizer file size")
    let total = fromIntegral size :: Int
    bracket (mallocBytes total :: IO (Ptr Word8)) free $ \p -> do
        k <- hGetBuf h p total
        unless (k == total) (error "truncated tokenizer data")
        mx <- wordAt p 0
        unless (mx>0 && mx<=1048576) (error "invalid token length limit")
        xs <- entries p total mx n 4 []
        return (Tok n (build (zip [0..] xs)) (build (sortBy (\(a,_) (b,_) -> compare a b) (zip (map snd xs) [0..]))))
  where
    forceBytes [] = ()
    forceBytes (x:xs) = x `seq` forceBytes xs
    entries p total mx left off acc
        | left == 0 = do
            unless (off == total) (error "trailing tokenizer data")
            return (reverse acc)
        | otherwise = do
            unless (total-off>=8) (error "truncated tokenizer header")
            w <- wordAt p off
            len <- wordAt p (off+4)
            unless (len<=mx) (error "invalid token length")
            let start = off+8
                count = fromIntegral len :: Int
            unless (count<=total-start) (error "truncated tokenizer data")
            bytes <- peekArray count (p `plusPtr` start :: Ptr Word8)
            let score = float w
                str = map (chr . fromIntegral) bytes
            score `seq` forceBytes bytes `seq` entries p total mx (left-1) (start+count) ((score,str):acc)
utf8 c | x<128 = [c]
       | x<2048 = map chr [192+x `div` 64,128+x `mod` 64]
       | x<65536 = map chr [224+x `div` 4096,128+x `div` 64 `mod` 64,128+x `mod` 64]
       | otherwise = map chr [240+x `div` 262144,128+x `div` 4096 `mod` 64,128+x `div` 64 `mod` 64,128+x `mod` 64]
  where x=ord c
encode :: Tokenizer -> String -> [Int]
encode (Tok _ a index) text = merge (1 : prefix ++ concatMap initial text)
  where
    prefix = if null text then [] else [findSpace]
    findSpace = case find " " index of Just i -> i; Nothing -> error "missing space token"
    initial c = let b=utf8 c in case find b index of Just i -> [i]; Nothing -> map ((+3).ord) b
    merge ids = case foldl' best Nothing (zip3 [0..] ids (drop 1 ids)) of
        Nothing -> ids
        Just (_,i,t) -> merge (take i ids ++ [t] ++ drop (i+2) ids)
    best old (i,x,y) = case find (snd (at a x) ++ snd (at a y)) index of
        Nothing -> old
        Just t -> let s=fst (at a t) in case old of
            Just (z,_,_) | z>=s -> old
            _ -> Just (s,i,t)
piece :: Tokenizer -> Int -> Int -> String
piece (Tok n a _) prev t
    | t<0 || t>=n = error "invalid token"
    | t==1 || t==2 = ""
    | otherwise = let p=snd (at a t); q=if prev==1 && take 1 p==" " then drop 1 p else p in
        case q of ['<','0','x',x,y,'>'] | hex x>=0 && hex y>=0 -> [chr (16*hex x+hex y)]; _ -> q
  where hex c | c>='0' && c<='9'=ord c-48 | c>='A' && c<='F'=ord c-55 | c>='a' && c<='f'=ord c-87 | otherwise = -1
