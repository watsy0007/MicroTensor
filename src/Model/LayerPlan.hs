module Model.LayerPlan (LayerPlan, prepareLayerPlan, runLayerPlan) where
import Model.LayerGraph
import Model.AttentionPlan (buildAttention, checkPosition)
import Model.FFNPlan (buildFFN)
import Model.TransformerTypes
import Runtime.PlanBuilder
import GGUF.Architecture (ModelSpec(..))

newtype LayerPlan b = LayerPlan (Step b)

prepareLayerPlan :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (LayerPlan b)
prepareLayerPlan s = let make = buildFFN s; attend = buildAttention s in \layer weights ops buffers -> do
    let after pos = opEmit ops (show pos ++ "_attn_" ++ show layer) (embeddingDim s) (physical buffers X)
        Build build = do
            a <- attend layer weights ops buffers after (Bound X 0)
            make weights ops buffers a
    (Bound _ output,_,tasks) <- build 1 []
    execute <- compileGraph ops buffers layer output (reverse tasks)
    return (LayerPlan (\pos trace -> checkPosition s pos >> execute pos trace))

runLayerPlan :: LayerPlan b -> Integer -> Trace b -> IO ()
runLayerPlan (LayerPlan execute) = execute
