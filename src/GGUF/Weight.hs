-- | Bridge validated GGUF storage to compiler weights without a second lookup.
module GGUF.Weight (MappedWeight, openWeight, openWeightView) where

import Compiler.Weights (Weight, weight, weightResource)
import GGUF.Mapped (MappedModel)
import GGUF.Storage
import GGUF.Tensor (GGMLType(F32,Q8_0), tensorShape)

type MappedWeight = Weight GGMLType StorageView

openWeight :: MappedModel -> String -> IO MappedWeight
openWeight model name = do
    view <- openStorageView model name
    let layout = viewLayout view
        dims = reverse (map toInteger (tensorShape (viewInfo view)))
        bad reason = ioError (userError (name ++ ": " ++ reason))
    case (storageType layout, dims) of
        (F32, _) -> either bad return (weight dims layout view)
        (Q8_0, [_,_]) -> either bad return (weight dims layout view)
        _ -> bad "unsupported weight format or rank"

-- Existing decoder kernels consume the same checked view, including its
-- mapping-liveness checks. No dequantization or weight copy at bind time.
openWeightView :: MappedModel -> String -> IO StorageView
openWeightView m name = fmap weightResource (openWeight m name)
