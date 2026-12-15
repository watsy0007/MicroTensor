{-# LANGUAGE ForeignFunctionInterface #-}
module Checkpoint (withCheckpoint, loadedForward, layout) where
import Tensor
import Llama
import NN (linear)
import qualified StorageCPU as S
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Foreign.C.String (withCString, CString)
import Foreign.Marshal.Array (allocaArray, peekArray)
import Control.Monad (unless)

foreign import ccall "mt_checkpoint_header" header :: CString -> Ptr Int64 -> IO Int64
foreign import ccall "mt_checkpoint_read" readWeights :: CString -> Int64 -> Int64 -> Ptr Float -> IO Int64

type Spec = (StorageId, Shape, Integer)
-- Llama2.c legacy FP32: seven signed little-endian int32 fields.
layout :: [Int64] -> Integer -> Either String (Config,[Spec],StorageId)
layout [m,f,l,h,j,v,t] bytes
    | any (<=0) [m,f,l,h,j,t] || v == 0 || v == (-2147483648) = Left "invalid header"
    | m `mod` h /= 0 || h `mod` j /= 0 || odd (m `div` h) = Left "invalid heads"
    | any (> toInteger (maxBound :: Int)) (map toInteger [m,f,l,h,j,abs v,t]) = Left "header overflow"
    | expected /= bytes = Left "checkpoint size mismatch"
    | not (all validShape dims) = Left "weight shape overflow"
    | otherwise = Right (c,zipWith3 (,,) [0..] dims adjusted, if v>0 then 0 else length dims-1)
  where
    [a,b,n,q,k,z,s] = map fromIntegral [m,f,l,h,j,abs v,t]
    c = Config a b n q k z s 1e-5 10000
    d = a `div` q; kd = k*d
    mi=toInteger m; fi=toInteger f; li=toInteger l; vi=abs (toInteger v); ti=toInteger t; di=mi `div` toInteger h; ki=toInteger j*di
    body = vi*mi + li*(2*mi+2*mi*mi+2*ki*mi+3*fi*mi)+mi
    expected = 28+4*(body+ti*di+if v<0 then vi*mi else 0)
    groups = [[a],[a,a],[kd,a],[kd,a],[a,a],[a],[b,a],[a,b],[b,a]]
    dims = [ [z,a] ] ++ concatMap (replicate n) groups ++ [[a]] ++ (if v<0 then [[z,a]] else [])
    offsets = take (length dims) (scanl (\o sh -> o+4*product (map toInteger sh)) 28 dims)
    -- Legacy checkpoint contains two unused RoPE tables before untied classifier.
    ropeBytes = 4*ti*di
    adjusted = if v<0 then init offsets ++ [last offsets+ropeBytes] else offsets
layout _ _ = Left "invalid header length"

withCheckpoint :: FilePath -> (Config -> Graph ModelWeights -> [(StorageId, S.Buffer)] -> IO a) -> IO a
withCheckpoint path action = withCString path $ \p -> allocaArray 7 $ \hp -> do
    size <- header p hp
    unless (size >= 28) (error "cannot read checkpoint header")
    hs <- peekArray 7 hp
    case layout hs (toInteger size) of
        Left e -> error e
        Right (c,specs,out) -> load p specs [] $ \bindings -> action c (weights c specs out) bindings
  where
    load _ [] acc k = k (reverse acc)
    load p ((i,sh,off):xs) acc k = S.withBuffer (numel sh) $ \b -> do
        r <- S.withPtr b (numel sh) $ readWeights p (fromIntegral off) (fromIntegral (numel sh))
        unless (r == 0) (error "checkpoint read failed")
        load p xs ((i,b):acc) k

weights c specs out = do
    ts <- mapM (\(i,sh,_) -> external sh i) specs
    let n=layerCount c; at g i=ts !! (1+g*n+i)
        layer i=LayerWeights (at 0 i) (at 1 i) (at 2 i) (at 3 i) (at 4 i) (at 5 i) (at 6 i) (at 7 i) (at 8 i)
    return (ModelWeights (head ts) (map layer [0..n-1]) (ts !! (1+9*n)) (ts !! out))

-- Gather directly from persistent weights, then use StorageCPU graph.
loadedForward :: Config -> Graph ModelWeights -> [(StorageId, S.Buffer)] -> [Int] -> IO [Float]
loadedForward c wg bs ids = do
    unless (not (null ids) && length ids <= contextLength c) (error "invalid sequence length")
    case lookup 0 bs of
        Nothing -> error "missing embedding"
        Just e -> S.gatherRows e (vocabSize c) (modelDim c) ids $ \x -> do
            let key=length bs
                g=do w <- wg; a <- external [length ids,modelDim c] key; hiddenFrom c w a >>= linear (outputWeight w)
            case S.compile g of
                Left err -> error err
                Right plan -> S.withSessionBindings plan ((key,x):bs) S.runSession
