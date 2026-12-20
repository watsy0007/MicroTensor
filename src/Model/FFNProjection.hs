module Model.FFNProjection (FFNProjection, ffnProjection, runGateUp, runDown) where
import Model.Projection

data FFNProjection w b = FFNProjection (ProjectionGroup w b) (ProjectionGroup w b)

-- Bind existing resolved weights and workspace buffers once per layer.
ffnProjection :: Integer -> Integer -> w -> w -> w -> b -> b -> b -> b
    -> Either String (FFNProjection w b)
ffnProjection d f gate up down z g u y = do
    a <- projectionGroup d z [Projection "ffn_gate" f gate g, Projection "ffn_up" f up u]
    b <- projectionGroup f g [Projection "ffn_down" d down y]
    return (FFNProjection a b)

runGateUp, runDown :: (Integer -> b -> IO ()) -> (String -> w -> b -> b -> IO ())
    -> FFNProjection w b -> IO ()
runGateUp prepare project (FFNProjection a _) = runProjectionGroup prepare project a
runDown prepare project (FFNProjection _ b) = runProjectionGroup prepare project b
