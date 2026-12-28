module Model.LayerPlan (LayerPlan, prepareLayerPlan, runLayerPlan) where
import Model.LayerGraph
import Model.AttentionPlan (buildAttention)
import Model.FFNPlan (buildFFN)
import Model.TransformerTypes
import Runtime.PlanBuilder
import GGUF.Architecture (ModelSpec(..))

newtype LayerPlan b = LayerPlan (Step b)

prepareLayerPlan :: ModelSpec -> Integer -> LayerWeights w -> TransformerOps w b
    -> TransformerBuffers b -> Either String (LayerPlan b)
prepareLayerPlan s = let make = buildFFN s in \layer weights ops buffers -> do
    let after pos = opEmit ops (show pos ++ "_attn_" ++ show layer) (embeddingDim s) (physical buffers X)
        Build build = do
            a <- buildAttention s layer weights ops buffers after (Bound X 0)
            make weights ops buffers a
    (Bound _ output,_,tasks) <- build 1 []
    fmap LayerPlan (compileGraph ops buffers layer output (reverse tasks))

runLayerPlan :: LayerPlan b -> Integer -> Trace b -> IO ()
runLayerPlan (LayerPlan execute) = execute
