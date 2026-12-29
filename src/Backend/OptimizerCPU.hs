{-# LANGUAGE ForeignFunctionInterface #-}
-- | Match scheduled expressions once per session. Never assume a particular
-- parameter order or a contiguous gradient after a transpose.
module Backend.OptimizerCPU (prepare, matches, prepareMulti, multiCount) where

import Runtime.Plan
import Compiler.Plan (deps)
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

foreign import ccall "mt_adam_step" adamStep ::
    P -> P -> P -> P -> P -> P -> P -> P -> P ->
    Int64 -> Int64 -> Int64 -> Int64 ->
    Float -> Float -> Float -> Float -> Float -> Float -> Float -> IO ()

-- Execute at the first moment, while the gradient is still live. Later
-- scalar fills may reuse that storage, so capture their literal values.
-- Require fixed destinations, external old state and ready corrections.
type Multi = (NodeId,NodeId,NodeId,Ptr P -> Int64 -> IO (IO ()))
groups :: Plan -> [(Int,Int,Int)] -> [Multi]
groups plan@(Plan _ ts env _ _) phases =
    [(m,v,y,run) |
        (y,Apply w lr m a v b eps decay) <- kernels,
        Just (Moment False bm oldM um g cols r c) <- [lookup m kernels],
        Just (Moment True bv oldV uv h _ _ _) <- [lookup v kernels],
        g == h, m < v, v < y, a < m, b < m,
        all (`elem` direct) [m,v,y,a,b],
        all (`elem` external) [w,oldM,oldV],
        [y] == readers m, [y] == readers v,
        Just [b1,u1,b2,u2,rate,e] <- [mapM (\i -> lookup i fills) [bm,um,bv,uv,lr,eps]],
        Just wd <- [weightDecay decay],
        let run table n = do
                [dst,mu,nu,x,om,ov,d,ca,cb] <- mapM (peekElemOff table) [y,m,v,w,oldM,oldV,g,a,b]
                return (adamStep dst mu nu x om ov d ca cb n (fromIntegral cols)
                    (fromIntegral r) (fromIntegral c) b1 u1 b2 u2 rate e wd)]
  where
    kernels = [(tid t,k) | t <- updates plan phases, Just k <- [match env t]]
    direct = S.directRoots plan
    external = [i | (Plain (Node i _ (External _)),_) <- ts]
    fills = [(i,x) | (Plain (Node i [] (Fill x)),_) <- ts]
    readers i = [tid t | (t,_) <- ts, i `elem` deps t]
    weightDecay Nothing = Just 0
    weightDecay (Just (one,wd)) | lookup one fills == Just 1 = lookup wd fills
    weightDecay _ = Nothing

multiCount :: Plan -> [(Int,Int,Int)] -> Integer
multiCount plan phases = toInteger (length (groups plan phases))

-- Keep phase boundaries and the original command indices for profiling.
prepareMulti :: Plan -> [(Int,Int,Int)] -> S.Generated
prepareMulti plan phases = select
  where
    triples = groups plan phases
    starts = [(m,run) | (m,_,_,run) <- triples]
    skipped = concat [[v,y] | (_,v,y,_) <- triples]
    fallback = prepare plan phases
    select env t out table = case lookup (tid t) starts of
        Just run -> fmap Just (run table (fromIntegral (numel (tshape t))))
        Nothing | tid t `elem` skipped -> return (Just (return ()))
                | otherwise -> fallback env t out table
