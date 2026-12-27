module BenchCPUMemory where

import Tensor
import CPU (traceCPU, runCPUMany)
import qualified NodeIndex as I
import Runtime.Memory (LiveRange(..), planWorkspace)
import ValidateC31 (model)
import ValidateM10 (samples)
import Expr (lower)
import qualified MicroTensor as M
import Data.List (groupBy, sort)
import Control.Monad (unless)
import System.CPUTime (getCPUTime)

-- Only recorded allocations own storage. Each other CPU node borrows
-- its single source. Resolve transitive aliases before collecting uses.
ranges :: [Tensor] -> [Node] -> [(NodeId,Int)] -> [(LiveRange,Int)]
ranges outs ns allocations =
    [(LiveRange i i (lastUse i),n) | (i,n) <- allocations]
  where
    sizes = I.index allocations
    roots = I.index [(i,owner i s op) | Node i s op <- ns]
    root i = case I.findIndex i roots of
        Just r -> r
        Nothing -> error "missing owner"
    owner i s op = case I.findIndex i sizes of
        Just n | n == numel s -> i
        Nothing -> case op of
            Permute _ a -> root a
            Expand a -> root a
            Reshape a -> root a
            _ -> error "missing materialization"
        _ -> error "allocation size mismatch"
    uses = [(root a,i) | Node i _ op <- ns, a <- opRefs op] ++
           [(root (nodeId t),length ns) | t <- outs]
    groups = groupBy (\a b -> fst a == fst b) (sort uses)
    ends = I.index (map last groups)
    lastUse i = maybe i id (I.findIndex i ends)

-- Inclusive lifetimes. At equal positions, negative deltas sort first.
peak :: [(LiveRange,Int)] -> Int
peak rs = maximum (scanl (+) 0 (map snd (sort events)))
  where
    events = concat [[(a,n),(b+1,negate n)] | (LiveRange _ a b,n) <- rs]

measure label g = do
    (ys,outs,ns,allocs) <- traceCPU g >>= either error return
    reference <- runCPUMany g
    unless (reference == Right ys) (error "trace changed outputs")
    let rs = ranges outs ns allocs
        total = sum (map snd allocs)
        live = peak rs
    -- Force ranges before starting the placement timer.
    start <- live `seq` getCPUTime
    (arena,placed) <- either error return (planWorkspace rs)
    end <- arena `seq` getCPUTime
    let planMs = fromIntegral (end-start) / 1e9 :: Double
        fits (i,n) (j,off) = i == j && off >= 0 && n <= arena-off
    unless (length placed == length allocs && and (zipWith fits allocs placed))
        (error "invalid arena placement")
    unless (live <= arena && arena <= total) (error "invalid memory bounds")
    putStrLn (unwords [label,show (length ns),show (length allocs),
                       show (4*total),show (4*live),show (4*arena),show planMs])
    return (total,live,arena)

check label expected g = do
    actual <- measure label g
    unless (actual == expected) (error (label ++ " " ++ show actual))

ffn rows n pass = do
    let x = M.tensor [rows,2] (take (2*rows) (cycle (head samples)))
        g = lower (model "plain" pass n x)
    _ <- measure (pass ++ "-" ++ show rows ++ "x" ++ show n) (fmap (:[]) g)
    return ()

main :: IO ()
main = do
    putStrLn "case nodes allocations requested_B live_peak_B arena_B plan_ms"
    check "chain" (16,8,8) $ do
        x <- fill [4] 1
        y <- neg x >>= neg >>= neg
        return [y]
    check "alias-output" (16,12,12) $ do
        x <- fill [2,2] 1
        v <- transpose x >>= transpose >>= reshape [4]
        y <- neg x >>= neg >>= neg
        return [v,y,v]
    check "reshape-copy" (12,8,8) $ do
        x <- input [2,2] [1..4]
        y <- transpose x >>= reshape [4] >>= neg
        return [y]
    check "broadcast" (9,9,9) $ do
        x <- scalar 2
        y <- expand [8] x >>= neg
        return [y]
    mapM_ (\n -> mapM_ (ffn 2 n) ["forward","loss","grad"]) [4,16,32]
    mapM_ (ffn 128 4) ["forward","grad"]
