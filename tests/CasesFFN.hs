module CasesFFN (ffnCases, invalidFFN) where

import qualified Tensor as T
import Model.FFN (ffn)

-- Distinct non-square matrices catch gate/up swaps and layout mistakes.
ffnCases :: [(String,T.Graph [T.Tensor],[Float])]
ffnCases = [("ffn-" ++ show r ++ "-" ++ show d ++ "-" ++ show h ++ "-" ++ show seed,
             graph r d h seed, reference r d h seed)
           | (r,d,h) <- [(1,1,1),(1,3,5),(2,5,3),(8,31,33),(1,32,64)], seed <- [0,1,2]]

eps :: Float
eps = 0.00001
values :: Int -> Int -> [Float]
values seed n = [fromIntegral ((i*7+seed*11) `mod` 23-11)/16 | i <- [0..n-1]]
inputs r d seed = if seed == 0 then replicate (r*d) 0 else values seed (r*d)
norms d = map (+1) (values 3 d)
graph r d h seed = do
    x <- T.input [r,d] (inputs r d seed)
    n <- T.input [d] (norms d)
    g <- T.input [h,d] (values 4 (h*d))
    u <- T.input [h,d] (values 5 (h*d))
    w <- T.input [d,h] (values 6 (d*h))
    y <- ffn eps n g u w x
    return [y]

-- Independent list-based Double reference, not Tensor/NN/Compiler code.
reference :: Int -> Int -> Int -> Int -> [Float]
reference r d h seed = map realToFrac (concatMap row (chunks d (dbl (inputs r d seed))))
  where
    dbl :: [Float] -> [Double]
    dbl = map realToFrac
    chunks _ [] = []
    chunks n xs = take n xs : chunks n (drop n xs)
    project n w x = map (sum . zipWith (*) x) (chunks n (dbl w))
    row x = let scale = sqrt (sum (map (\v -> v*v) x)/fromIntegral d + realToFrac eps)
                z = zipWith (\w v -> w*v/scale) (dbl (norms d)) x
                g = project d (values 4 (h*d)) z
                u = project d (values 5 (h*d)) z
                a = zipWith (\v w -> v/(1+exp (-v))*w) g u
            in zipWith (+) x (project h (values 6 (d*h)) a)

invalidFFN :: [T.Graph T.Tensor]
invalidFFN = [bad e xs ns gs us ds | (e,xs,ns,gs,us,ds) <-
    [(0,[1,3],[3],[5,3],[5,3],[3,5]),
     (eps,[3],[3],[5,3],[5,3],[3,5]),
     (eps,[1,3],[1],[5,3],[5,3],[3,5]),
     (eps,[1,3],[3],[5,3],[4,3],[3,5]),
     (eps,[1,3],[3],[5,3],[5,3],[4,5]),
     (eps,[1,3],[3],[5,2],[5,2],[2,5])]]
  where
    bad e xs ns gs us ds = do
        x <- T.fill xs 1
        n <- T.fill ns 1
        g <- T.fill gs 1
        u <- T.fill us 1
        d <- T.fill ds 1
        ffn e n g u d x
