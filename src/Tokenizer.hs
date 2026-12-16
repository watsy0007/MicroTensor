{-# LANGUAGE ForeignFunctionInterface #-}
module Tokenizer (Tokenizer, withTokenizer, encode, encodeReference, piece, vocabularySize) where
import Data.Char (chr,ord)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr,nullPtr)
import Foreign.C.String (CString,withCString)
import Foreign.Marshal.Array (withArray,peekArray,allocaArray)
import Control.Exception (bracket)
import Control.Monad (unless)
data Tokenizer = Tok Int (Ptr ())
foreign import ccall "mt_tok_open" open :: CString -> Int64 -> IO (Ptr ())
foreign import ccall "mt_tok_close" close :: Ptr () -> IO ()
foreign import ccall "mt_tok_find" findRaw :: Ptr () -> Ptr Word8 -> Int64 -> IO Int64
foreign import ccall "mt_tok_pair" pairRaw :: Ptr () -> Int64 -> Int64 -> IO Int64
foreign import ccall "mt_tok_len" lenRaw :: Ptr () -> Int64 -> IO Int64
foreign import ccall "mt_tok_bytes" bytesRaw :: Ptr () -> Int64 -> IO (Ptr Word8)
foreign import ccall "mt_tok_score" scoreRaw :: Ptr () -> Int64 -> IO Float
vocabularySize (Tok n _) = n
withTokenizer :: FilePath -> Int -> (Tokenizer -> IO a) -> IO a
withTokenizer path n action = withCString path $ \s -> bracket (open s (fromIntegral n)) close $ \p -> do
    unless (p /= nullPtr) (error "invalid tokenizer or allocation failure")
    action (Tok n p)
find (Tok _ p) s = withArray (map (fromIntegral . ord) s :: [Word8]) $ \b -> do
    i <- findRaw p b (fromIntegral (length s))
    return (fromIntegral i :: Int)
utf8 c | x<128 = [c]
       | x<2048 = map chr [192+x `div` 64,128+x `mod` 64]
       | x<65536 = map chr [224+x `div` 4096,128+x `div` 64 `mod` 64,128+x `mod` 64]
       | otherwise = map chr [240+x `div` 262144,128+x `div` 4096 `mod` 64,128+x `div` 64 `mod` 64,128+x `mod` 64]
  where x=ord c
foreign import ccall "mt_bpe_open" bpeOpen :: Ptr () -> Ptr Int64 -> Int64 -> IO (Ptr ())
foreign import ccall "mt_bpe_close" bpeClose :: Ptr () -> IO ()
foreign import ccall "mt_bpe_step" bpeStep :: Ptr () -> IO Int64
foreign import ccall "mt_bpe_collect" bpeCollect :: Ptr () -> Ptr Int64 -> IO Int64
initialTokens :: Tokenizer -> String -> IO [Int]
initialTokens t text = do
    prefix <- if null text then return [] else do
        i <- find t " "
        if i<0 then error "missing space token" else return [i]
    xs <- mapM initial text
    return (1 : prefix ++ concat xs)
  where
    initial c = do
        let b=utf8 c
        i <- find t b
        return (if i<0 then map ((+3).ord) b else [i])
encode :: Tokenizer -> String -> IO [Int]
encode t@(Tok _ p) text = do
    ids <- initialTokens t text
    let n = length ids
    withArray (map fromIntegral ids :: [Int64]) $ \input ->
        bracket (bpeOpen p input (fromIntegral n)) bpeClose $ \ws -> do
            unless (ws /= nullPtr) (error "BPE allocation failure")
            let loop = do
                    k <- bpeStep ws
                    case k of
                        0 -> return ()
                        1 -> loop
                        _ -> error "BPE workspace failure"
            loop
            allocaArray n $ \out -> do
                k <- bpeCollect ws out
                unless (k > 0 && k <= fromIntegral n) (error "invalid BPE output count")
                xs <- peekArray (fromIntegral k) out
                force xs `seq` return (map fromIntegral xs)
  where
    force [] = ()
    force (x:xs) = x `seq` force xs
encodeReference :: Tokenizer -> String -> IO [Int]
encodeReference t@(Tok _ p) text = do
    ids <- initialTokens t text
    merge ids
  where
    merge ids = do
        choice <- best Nothing 0 ids
        case choice of
            Nothing -> return ids
            Just (_,i,k) -> merge (take i ids ++ [k] ++ drop (i+2) ids)
    best old i (x:y:ys) = do
        k <- pairRaw p (fromIntegral x) (fromIntegral y)
        next <- if k<0 then return old else do
            s <- scoreRaw p k
            return (case old of Just (z,_,_) | z>=s -> old; _ -> Just (s,i,fromIntegral k))
        next `seq` best next (i+1) (y:ys)
    best old _ _ = return old
piece :: Tokenizer -> Int -> Int -> IO String
piece (Tok n p) prev t
    | t<0 || t>=n = error "invalid token"
    | t==1 || t==2 = return ""
    | otherwise = do
        k <- lenRaw p (fromIntegral t)
        b <- bytesRaw p (fromIntegral t)
        xs <- peekArray (fromIntegral k) b
        force xs `seq` return (decode (map (chr . fromIntegral) xs))
  where
    force [] = ()
    force (x:xs) = x `seq` force xs
    decode s = let q=if prev==1 && take 1 s==" " then drop 1 s else s in
        case q of ['<','0','x',x,y,'>'] | hex x>=0 && hex y>=0 -> [chr (16*hex x+hex y)]; _ -> q
    hex c | c>='0' && c<='9'=ord c-48 | c>='A' && c<='F'=ord c-55 | c>='a' && c<='f'=ord c-87 | otherwise = -1
