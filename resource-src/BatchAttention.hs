{-# LANGUAGE ForeignFunctionInterface #-}
module BatchAttention (withBatchAttention, runBatchAttention) where
import qualified StorageCPU as S
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Control.Monad (unless)

foreign import ccall "mt_batch_attention" cAttention :: Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> IO Int64

data BatchAttention = BatchAttention Int Int Int Int Int S.Buffer

-- Scratch is one score row, reused across queries and heads.
withBatchAttention :: Int -> Int -> Int -> Int -> Int -> (BatchAttention -> IO a) -> IO a
withBatchAttention cap b h j d action
    | not (cap>0 && b>0 && b<=cap && h>0 && j>0 && h `mod` j==0 && d>0 && fits [b,h,d] && fits [cap,j,d]) = error "invalid batch attention shape"
    | otherwise = S.withBuffer cap $ \scratch -> action (BatchAttention cap b h j d scratch)
  where fits xs = product (map toInteger xs) <= toInteger (maxBound :: Int) `div` 4

-- Contiguous Q/output [B,H,D], K/V [capacity,J,D]. Caller owns buffers.
runBatchAttention :: BatchAttention -> Int -> S.Buffer -> S.Buffer -> S.Buffer -> S.Buffer -> IO ()
runBatchAttention (BatchAttention cap b h j d scratch) start q k v out = do
    unless (start>=0 && start<=cap-b) (error "invalid attention start")
    let nq=b*h*d; nk=cap*j*d
    ps <- sequence [S.withPtr q nq return,S.withPtr k nk return,S.withPtr v nk return,S.withPtr out nq return,S.withPtr scratch cap return]
    unless (distinct ps) (error "attention buffers alias")
    S.withPtr q nq $ \qp -> S.withPtr k nk $ \kp -> S.withPtr v nk $ \vp -> S.withPtr out nq $ \op -> S.withPtr scratch cap $ \sp -> do
        ok <- cAttention op qp kp vp sp (f cap) (f b) (f h) (f j) (f d) (f start)
        unless (ok==1) (error "native batch attention rejected")
  where
    f = fromIntegral
    distinct [] = True
    distinct (x:xs) = x `notElem` xs && distinct xs
