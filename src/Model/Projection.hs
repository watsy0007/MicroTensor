module Model.Projection
    (Projection(..), ProjectionGroup, projectionGroup, runProjectionGroup, ProjectionStep(..), scheduleProjections) where

import Tensor (NodeId)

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

-- A projection carries its logical input version, not a buffer identity.
-- Ordinary steps are barriers. The caller guarantees nonaliasing outputs
-- and read-only inputs throughout a consecutive projection run.
data ProjectionStep w b a
    = Compute a
    | Project NodeId Integer b (Projection w b) a

-- Run after dependency validation and DCE. Preserve order; never move a
-- projection across a compute barrier or a different input version.
scheduleProjections :: [ProjectionStep w b a]
    -> Either String [Either a (ProjectionGroup w b,[a])]
scheduleProjections [] = Right []
scheduleProjections (Compute a:rest) = do
    tailSteps <- scheduleProjections rest
    return (Left a:tailSteps)
scheduleProjections (Project i n input p a:rest) = do
    let (same,remaining) = span matches rest
        pairs = (p,a):[(q,b) | Project _ _ _ q b <- same]
    group <- projectionGroup n input (map fst pairs)
    tailSteps <- scheduleProjections remaining
    return (Right (group,map snd pairs):tailSteps)
  where
    matches (Project j m _ _ _) = i == j && n == m
    matches _ = False
