module BatchKV (writeKVRows) where
import qualified StorageCPU as S
import Control.Monad (unless)
import Foreign.Marshal.Array (copyArray, advancePtr)

-- All four buffers must be distinct and privately owned by the caller.
-- Layout: [context, kvHeads, headDim], contiguous FP32 rows.
-- Validate both sources and destinations before changing either cache.
writeKVRows :: Int -> Int -> Int -> Int -> S.Buffer -> S.Buffer -> S.Buffer -> S.Buffer -> IO ()
writeKVRows cap width start count kc vc k v = do
    unless (cap > 0 && width > 0 && cap <= (maxBound :: Int) `div` 4 `div` width && start >= 0 && count > 0 && start <= cap && count <= cap-start) (error "invalid KV range")
    let n = count*width; off = start*width; total = cap*width
    -- Snapshot addresses without nesting locks, so alias rejection cannot deadlock.
    ps <- sequence [S.withPtr kc total return,S.withPtr vc total return,S.withPtr k n return,S.withPtr v n return]
    unless (distinct ps) (error "KV buffers alias")
    S.withPtr kc total $ \a -> S.withPtr vc total $ \b ->
        S.withPtr k n $ \x -> S.withPtr v n $ \y -> do
            copyArray (advancePtr a off) x n
            copyArray (advancePtr b off) y n
  where
    distinct [] = True
    distinct (x:xs) = x `notElem` xs && distinct xs
