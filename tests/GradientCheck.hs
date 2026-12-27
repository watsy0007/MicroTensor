-- | Compare a VJP with central differences of dot(seed, f(x)).
-- Only the backward pass uses Autodiff. The forward dot runs outside Graph.
module GradientCheck (checkVJP) where

import Tensor
import CPU (runCPU)
import Autodiff (vjp)

checkVJP :: String -> Shape -> [Float] -> (Tensor -> Graph Tensor)
         -> Shape -> [Float] -> IO ()
checkVJP name sx xs f sy seed = do
    let run g = do
            r <- runCPU g
            case r of
                Left err -> error (name ++ ": " ++ err)
                Right vs -> return vs
        forward values = do
            x <- input sx values
            y <- f x
            check (shape y == sy) "unexpected output shape"
            return (x,y)
        score values = do
            ys <- run (fmap snd (forward values))
            return (sum (zipWith (*) seed ys))
        diff (i,x) = do
            let h = 0.005 * max 1 (abs x)
                at v = score (take i xs ++ [v] ++ drop (i+1) xs)
            hi <- at (x+h)
            lo <- at (x-h)
            return ((hi-lo)/((x+h)-(x-h)))
        close a b = abs (a-b) <= 0.0001 + 0.0005 * max (abs a) (abs b)
        finite v = not (isNaN v || isInfinite v)
    actual <- run $ do
        (x,y) <- forward xs
        d <- input sy seed
        dx <- fmap head (vjp y d [x])
        check (shape dx == sx) "unexpected gradient shape"
        return dx
    reference <- mapM diff (zip [0..] xs)
    let bad = [(i,a,b) | (i,(a,b)) <- zip [0::Int ..] (zip actual reference),
                         not (finite a && finite b && close a b)]
    if length actual /= length xs then error (name ++ ": gradient length")
    else if null bad then putStrLn (name ++ " PASS n=" ++ show (length xs)
        ++ " max_abs=" ++ show (maximum (zipWith (\a b -> abs (a-b)) actual reference)))
    else error (name ++ " (index, AD, numerical) " ++ show bad)
