{-# LANGUAGE ForeignFunctionInterface #-}
-- | Fixed-shape FP32 training on the native CPU backend.
module MicroTensor.Training
    ( Schema, Values, Loss, Program, Session, compileSGD, withSession
    , step, parameters, valueAndGrad
    ) where

import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Control.Concurrent.MVar (MVar, newMVar, modifyMVar, withMVar)
import Control.Monad (zipWithM, zipWithM_, unless)
import qualified Autodiff as AD
import Expr (Expr(Ref, InvalidE), lower)
import qualified Tensor as T
import qualified StorageCPU as S

foreign import ccall "mt_all_finite" allFinite :: Ptr Float -> Int64 -> IO Int64

finite :: (String,T.Shape) -> S.Buffer -> IO Bool
finite (_,dims) b = S.withPtr b n $ \p -> fmap (==1) (allFinite p (fromIntegral n))
  where n = T.numel dims

type Schema = [(String,T.Shape)]
type Values = [(String,[Float])]
type Loss = (String -> Expr) -> Expr

-- IDs are assigned by declaration order, independent of binding order or value.
-- The first schema holds trainable parameters, the second holds batch inputs.
data Program = Program Schema Schema S.Plan

build :: Maybe Float -> Schema -> Schema -> Loss -> Either String Program
build rate ps inputs loss = do
    let fields = ps ++ inputs
        names = map fst fields
    unless (not (null ps)) (Left "training: no parameters")
    unless (all (\k -> not (null k) && length (filter (==k) names) == 1) names)
        (Left "training: empty or duplicate name")
    plan <- S.compileMany $ do
        ts <- zipWithM T.external (map snd fields) [0..]
        let weights = take (length ps) ts
            get k = case lookup k (zip names ts) of
                Just t -> Ref t
                Nothing -> InvalidE ("training: unknown name " ++ k)
        y <- lower (loss get)
        ds <- AD.gradients y weights
        outputs <- case rate of
            Nothing -> return ds
            Just lr -> do
                eta <- T.scalar lr
                zipWithM (\w d -> T.mul eta d >>= T.sub w) weights ds
        return (y:outputs)
    unless (S.outputShapes plan == ([]:map snd ps)) (Left "training: output shapes")
    S.forcePlan plan `seq` return (Program ps inputs plan)

compileSGD :: Float -> Schema -> Schema -> Loss -> Either String Program
compileSGD lr
    | lr > 0 && not (isInfinite lr) = build (Just lr)
    | otherwise = \_ _ _ -> Left "training: expected finite positive learning rate"

bind :: Schema -> Values -> Either String [[Float]]
bind schema values = do
    unless (length schema == length values) (Left "training: binding count")
    mapM field schema
  where
    field (k,s) = case lookup k values of
        Just xs | length xs == T.numel s -> Right xs
        _ -> Left ("training: missing or wrong size for " ++ k)

buffers :: Schema -> ([S.Buffer] -> IO a) -> IO a
buffers [] f = f []
buffers ((_,s):rest) f = S.withBuffer (T.numel s) $ \b ->
    buffers rest (f . (b:))

readValues :: Schema -> [S.Buffer] -> IO Values
readValues = zipWithM (\(k,s) b -> do
    xs <- S.readBuffer b (T.numel s)
    return (k,xs))

execute :: S.PersistentSession -> S.Buffer -> [S.Buffer] -> IO Float
execute session out dst = do
    S.runPersistentManyInto session (out:dst)
    xs <- S.readBuffer out 1
    return (head xs)

-- | One-shot diagnostic. Returns gradients in parameter declaration order.
valueAndGrad :: Schema -> Schema -> Loss -> Values -> Values -> IO (Either String (Float,Values))
valueAndGrad ps inputs loss initial batch = case prepare of
    Left e -> return (Left e)
    Right (Program _ _ plan, xs) ->
        buffers (ps ++ inputs) $ \src -> buffers ps $ \dst -> S.withBuffer 1 $ \out -> do
            zipWithM_ S.writeBuffer src xs
            S.withPersistentBindings plan (zip [0..] src) $ \session -> do
                y <- execute session out dst
                ds <- readValues ps dst
                return (Right (y,ds))
  where
    prepare = do
        p <- build Nothing ps inputs loss
        ws <- bind ps initial
        bs <- bind inputs batch
        return (p,ws ++ bs)

-- Each prepared session pins a fixed source bank. Write the complete next
-- state into the other bank before switching. No weight lists on the hot path.
data Bank = Bank [S.Buffer] S.PersistentSession
data Session = Session Schema Schema [S.Buffer] S.Buffer (MVar (Bank,Bank))

withSession :: Program -> Values -> (Session -> IO a) -> IO (Either String a)
withSession (Program ps inputs plan) initial action = case bind ps initial of
    Left e -> return (Left e)
    Right ws -> buffers inputs $ \batch -> buffers ps $ \a -> buffers ps $ \b ->
        S.withBuffer 1 $ \out -> do
            zipWithM_ S.writeBuffer a ws
            let prepare src = S.withPersistentBindings plan (zip [0..] (src ++ batch))
            prepare a $ \sa -> prepare b $ \sb -> do
                state <- newMVar (Bank a sa,Bank b sb)
                fmap Right (action (Session ps inputs batch out state))

-- | Return the loss before the update. A rejected batch leaves state unchanged.
step :: Session -> Values -> IO (Either String Float)
step (Session ps inputs batch out state) values = case bind inputs values of
    Left e -> return (Left e)
    Right xs -> modifyMVar state $ \(current@(Bank _ session),next@(Bank dst _)) -> do
        zipWithM_ S.writeBuffer batch xs
        y <- execute session out dst
        valid <- zipWithM finite ps dst
        if isNaN y || isInfinite y || not (and valid)
            then return ((current,next),Left "training: non-finite loss or update")
            else return ((next,current),Right y)

parameters :: Session -> IO Values
parameters (Session ps _ _ _ state) = withMVar state $ \(Bank src _,_) -> readValues ps src
