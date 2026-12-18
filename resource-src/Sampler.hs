module Sampler (Sampling(..), sample) where
import Data.List (sortBy)
data Sampling = Sampling Float Int Float deriving (Show,Eq)
-- Park-Miller PRNG, explicit state, no random package.
sample :: Sampling -> Integer -> [Float] -> (Int,Integer)
sample (Sampling temp k p) seed xs
    | null xs || any bad xs || bad temp || bad p || temp<0 || k<0 || p<=0 || p>1 = error "invalid sampling input"
    | temp==0 = (fst (head ranked),seed)
    | otherwise = (choose (u*sum (map snd kept)) kept,next)
  where
    bad x = isNaN x || isInfinite x
    ranked = sortBy (\(_,a) (_,b) -> compare b a) (zip [0..] xs)
    top = if k==0 then ranked else take k ranked
    mx = snd (head ranked)
    weights = [(i,exp ((realToFrac x-realToFrac mx)/realToFrac temp)::Double) | (i,x)<-top]
    kept = nucleus (realToFrac p*sum (map snd weights)) weights
    nucleus _ []=[]
    nucleus a (z:zs)=z:if a<=snd z then [] else nucleus (a-snd z) zs
    next = (16807*(1+(seed-1) `mod` 2147483646)) `mod` 2147483647
    u = fromInteger next / 2147483647
    choose _ [(i,_)]=i
    choose a ((i,w):zs) | a<w=i | otherwise=choose (a-w) zs
    choose _ []=error "empty sampling distribution"
