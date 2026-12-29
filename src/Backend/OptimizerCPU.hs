{-# LANGUAGE ForeignFunctionInterface #-}
-- | Match scheduled expressions once per session. Never assume a particular
-- parameter order or a contiguous gradient after a transpose.
module Backend.OptimizerCPU (prepare, matches) where

import Runtime.Plan
import Tensor
import qualified StorageCPU as S
import Data.Int (Int64)
import Foreign.Ptr (Ptr,nullPtr)
import Foreign.Storable (peekElemOff)

type P = Ptr Float
foreign import ccall "mt_moment" moment :: P -> Int64 -> P -> P -> P -> P -> Int64 -> Int64 -> Int64 -> Int64 -> IO ()
foreign import ccall "mt_adaptive" adaptive :: P -> Int64 -> P -> P -> P -> P -> P -> P -> P -> P -> P -> IO ()

data Kernel = Moment Bool Int Int Int Int Int Int Int
            | Apply Int Int Int Int Int Int Int (Maybe (Int,Int))

match :: [(Int,View)] -> Task -> Maybe Kernel
match env (Fused _ s e) = case e of
    B Add (B Mul (Load beta) (Load old)) (B Mul (Load alpha) term)
        | scalar beta && scalar alpha && dense old -> case term of
            Load g -> moving False beta old alpha g
            B Mul (Load g) (Load h) | g == h -> moving True beta old alpha g
            _ -> Nothing
    B Sub base (B Mul (Load lr)
        (B Div (B Div (Load m) (Load a))
               (B Add (U Sqrt (B Div (Load v) (Load b))) (Load eps))))
        | all scalar [lr,a,b,eps] && all dense [m,v] -> case base of
            Load w | dense w -> Just (Apply w lr m a v b eps Nothing)
            B Mul (Load w) (B Sub (Load one) (B Mul (Load rate) (Load wd)))
                | dense w && scalar one && scalar wd && rate == lr ->
                    Just (Apply w lr m a v b eps (Just (one,wd)))
            _ -> Nothing
    _ -> Nothing
  where
    scalar i = case lookup i env of
        Just (View _ _ dims _) -> numel dims == 1
        _ -> False
    dense i = case lookup i env of
        Just (View _ _ dims st) -> dims == s && st == strides s
        _ -> False
    moving square beta old alpha g
        | dense g = Just (Moment square beta old alpha g (numel s) 0 1)
        | otherwise = case lookup g env of
            Just (View _ _ dims [r,c]) | dims == s ->
                Just (Moment square beta old alpha g (last s) r c)
            _ -> Nothing
match _ _ = Nothing

updates (Plan _ ts _ _ _) [(_,_,f),(_,_,b),_] = map fst (drop (f+b) ts)
updates _ _ = []

matches plan@(Plan _ _ env _ _) phases =
    toInteger (length [() | t <- updates plan phases, Just _ <- [match env t]])

prepare :: Plan -> [(Int,Int,Int)] -> S.Generated
prepare plan phases = select
  where
    ids = map tid (updates plan phases)
    select env t out table
        | tid t `notElem` ids = return Nothing
        | otherwise =
            let p = peekElemOff table
                n = fromIntegral (numel (tshape t))
            in case match env t of
                Just (Moment square beta old alpha g cols r c) -> do
                    [u,x,k,y] <- mapM p [beta,old,alpha,g]
                    return (Just (moment out n u x k y (fromIntegral cols)
                        (fromIntegral r) (fromIntegral c) (if square then 1 else 0)))
                Just (Apply w lr m a v b eps decay) -> do
                    [x,l,u,h,z,j,e] <- mapM p [w,lr,m,a,v,b,eps]
                    (one,wd) <- case decay of
                        Nothing -> return (nullPtr,nullPtr)
                        Just (i,k) -> do o <- p i; d <- p k; return (o,d)
                    return (Just (adaptive out n x l u h z j e one wd))
                Nothing -> return Nothing
