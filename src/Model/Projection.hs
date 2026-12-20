module Model.Projection
    (Projection(..), ProjectionGroup, projectionGroup, runProjectionGroup) where

-- Logical dimensions and opaque backend weight bindings. No FP32 conversion.
data Projection w b = Projection String Integer w b

data ProjectionGroup w b = ProjectionGroup Integer b [Projection w b]

projectionGroup :: Integer -> b -> [Projection w b] -> Either String (ProjectionGroup w b)
projectionGroup width input outputs
    | width <= 0 = Left "projection: invalid input width"
    | null outputs = Left "projection: empty group"
    | any invalid outputs = Left "projection: invalid output"
    | otherwise = Right (ProjectionGroup width input outputs)
  where
    invalid (Projection name n _ _) = null name || n <= 0

-- One preparation per shared input. The backend owns activation quantization.
-- Output buffers must not alias the input or each other.
runProjectionGroup :: (Integer -> b -> IO ())
    -> (String -> w -> b -> b -> IO ()) -> ProjectionGroup w b -> IO ()
runProjectionGroup prepare project (ProjectionGroup width input outputs) = do
    prepare width input
    mapM_ (\(Projection name _ weight output) -> project name weight input output) outputs
