-- | Bridge validated GGUF storage to compiler weights without a second lookup.
module GGUF.Weight (MappedWeight, openWeight, openWeightView, planProjection, bindProjection) where

import Compiler.Weights (Weight, weight, weightResource, LinearPlan, compileLinear, bindLinear)
import GGUF.Mapped (MappedModel)
import GGUF.Storage
import GGUF.Tensor (GGMLType(F32,Q8_0), tensorShape)

type MappedWeight = Weight GGMLType StorageView

openWeight :: MappedModel -> String -> IO MappedWeight
openWeight model name = do
    view <- openStorageView model name
    either (ioError . userError . ((name ++ ": ") ++)) return (fromView view)

fromView :: StorageView -> Either String MappedWeight
fromView view =
    let layout = viewLayout view
        dims = reverse (map toInteger (tensorShape (viewInfo view)))
    in case (storageType layout, dims) of
        (F32, _) -> weight dims layout view
        (Q8_0, [_,_]) -> weight dims layout view
        _ -> Left "unsupported weight format or rank"

-- Existing decoder kernels consume the same checked view, including its
-- mapping-liveness checks. No dequantization or weight copy at bind time.
openWeightView :: MappedModel -> String -> IO StorageView
openWeightView m name = fmap weightResource (openWeight m name)

planProjection :: Integer -> StorageView -> Either String (LinearPlan GGMLType StorageView)
planProjection rows view
    | rows <= 0 || rows > toInteger (maxBound :: Int) = Left "linear: invalid row count"
    | otherwise = fromView view >>= compileLinear (fromInteger rows)

bindProjection :: Integer -> Integer -> Integer -> StorageView -> Either String (LinearPlan GGMLType StorageView)
bindProjection m k n view = fromView view >>= bindLinear m k n
