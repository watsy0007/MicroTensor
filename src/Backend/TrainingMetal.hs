{-# LANGUAGE ForeignFunctionInterface #-}
-- | Recognize the scheduled MNIST MLP, including its saved SiLU tensors.
module Backend.TrainingMetal (prepare) where

import qualified StorageCPU as S
import Runtime.Plan
import Tensor
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peekElemOff)

type P = Ptr Float
foreign import ccall "mt_training_mlp_enabled" enabled :: IO Int64
foreign import ccall "mt_training_mlp" forward ::
    P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> IO ()

-- The first projection, scalar one and hidden activation reuse one slot.
-- The biased projection is dead when the second matmul reuses its slot.
-- Match views as well as shapes so slices and transposes cannot be mistaken
-- for contiguous inputs. Leave later tasks and phase indices unchanged.
match (Plan _ tasks env _ _) = case span external (map fst tasks) of
    (src,ts@(Plain (Node a [100,128] (MatMul x w)) :
             Fused z [100,128] (B Add (Load av) (Load b)) :
             Plain (Node one [] (Fill 1)) :
             Fused e [100,128] (U Exp (U Neg (Load z1))) :
             Fused d [100,128] (B Add (Load c) (Load e1)) :
             Fused h [100,128] (B Div (Load z2) (Load d1)) :
             Plain (Node m [100,10] (MatMul hv v)) :
             Fused y [100,10] (B Add (Load mv) (Load bias)) : _))
        | [z1,c,e1,z2,d1] == [z,one,e,z,d]
        , input src x [100,784] [784,1], input src w [784,128] [1,784]
        , input src b [128] [1], input src v [128,10] [1,128], input src bias [10] [1]
        , alias av a [100,128], alias hv h [100,128], alias mv m [100,10]
        , base a == base one, base a == base h, base z == base m
        , distinct (map base [h,m,e,d,y]) ->
            Just (map tid (take 8 ts),[x,w,b,v,bias,h,m,e,d,y])
    _ -> Nothing
  where
    external (Plain (Node _ _ (External _))) = True
    external _ = False
    base i = case lookup i env of
        Just (View _ o _ _) -> o
        Nothing -> error "missing training view"
    input src i dims steps = case lookup i env of
        Just (View r 0 s st) -> r `elem` map tid src && s == dims && st == steps
        _ -> False
    alias i root dims = case lookup i env of
        Just (View r o s st) -> r == root && o == base r && s == dims && st == strides s
        _ -> False
    distinct [] = True
    distinct (i:is) = i `notElem` is && distinct is

prepare :: Plan -> S.Generated -> IO S.Generated
prepare plan fallback = do
    use <- enabled
    if use == 0 then return fallback else case match plan of
        Just (first:rest,ids) -> return (\env t out table ->
            if tid t == first then do
                [x,w,b,v,bias,h,m,e,d,y] <- mapM (peekElemOff table) ids
                return (Just (forward x w b v bias h m e d y))
            else if tid t `elem` rest then return (Just (return ()))
            else fallback env t out table)
        _ -> return fallback
