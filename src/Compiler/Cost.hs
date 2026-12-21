-- | Count logical arithmetic and operand bytes; these estimates are not hardware timings or measured memory traffic.
module Compiler.Cost where
import Compiler.Kernel
import qualified Tensor as T
import GGUF.Tensor (GGMLType(F32,Q8_0))

-- Logical F32 expression work, not machine instructions or DRAM traffic.
-- Reduction counts one combine per element (including the identity).
-- A launch is an IR launch, not a physical GPU dispatch.
data Cost = Cost
    { arithmeticOps :: Integer, specialOps :: Integer
    , readBytes :: Integer, writeBytes :: Integer, launches :: Integer
    } deriving (Eq, Show)

zeroCost :: Cost
zeroCost = Cost 0 0 0 0 0

addCost :: Cost -> Cost -> Cost
addCost (Cost a b c d e) (Cost f g h i j) = Cost (a+f) (b+g) (c+h) (d+i) (e+j)

scaleCost :: Integer -> Cost -> Cost
scaleCost n (Cost a b c d e) = Cost (n*a) (n*b) (n*c) (n*d) (n*e)

scalarCost :: Scalar -> Cost
scalarCost Acc = zeroCost
scalarCost (Read _ _) = Cost 0 0 4 0 0
scalarCost (Unary u a) = addCost (scalarCost a) (case u of
    T.Neg -> Cost 1 0 0 0 0
    _ -> Cost 0 1 0 0 0)
scalarCost (Binary b a c) = addCost (addCost (scalarCost a) (scalarCost c))
    (case b of T.Div -> Cost 0 1 0 0 0; _ -> Cost 1 0 0 0 0)

-- Only valid lowered kernels are expected; reject invalid extents.
kernelCost :: Int -> Kernel -> Either String Cost
kernelCost n k
    | n <= 0 = Left "invalid launch extent"
    | otherwise = case k of
        Kernel a -> Right (finish rows (scaleCost rows (scalarCost a)))
        Reduction _ d a | d > 0 -> Right (finish rows (reduce d a))
        RowFusion _ d a b | d > 0 -> Right (finish (elements d)
            (addCost (reduce d a) (scaleCost (elements d) (scalarCost b))))
        _ -> Left "invalid reduction extent"
  where
    rows = toInteger n
    elements d = rows * toInteger d
    reduce d a = scaleCost (elements d) (addCost (scalarCost a) (Cost 1 0 0 0 0))
    finish outputs c = addCost c (Cost 0 0 0 (4*outputs) 1)

launchCost :: Launch -> Either String Cost
launchCost (Launch n _ k) = kernelCost n k

planCost :: [Launch] -> Either String Cost
planCost ls = fmap (foldl addCost zeroCost) (mapM launchCost ls)

-- Equivalent multiply/add work and minimum operand footprint, not logical
-- repeated activation reads. Quantization/dequantization work is excluded.
data MatVecCost = MatVecCost
    { matVecOps :: Integer, weightBytes :: Integer
    , inputBytes :: Integer, outputBytes :: Integer
    } deriving (Eq, Show)

matVecCost :: GGMLType -> Integer -> Integer -> Either String MatVecCost
matVecCost ty rows cols
    | rows <= 0 || cols <= 0 = Left "invalid matvec extent"
    | otherwise = case ty of
        F32 -> result (4*rows*cols)
        Q8_0 | cols `mod` 32 == 0 -> result (34*rows*(cols `div` 32))
        _ -> Left "unsupported matvec storage or alignment"
  where result bytes = Right (MatVecCost (2*rows*cols) bytes (4*cols) (4*rows))

-- One layer, one decode token, L includes the newly appended KV entry.
-- Score/value dot products only; softmax, scaling and indexing excluded.
-- scoreBytes is one materialized F32 score buffer, not its traffic.
data AttentionCost = AttentionCost
    { scoreOps :: Integer, valueOps :: Integer
    , uniqueKVBytes :: Integer, logicalKVBytes :: Integer
    , scoreBytes :: Integer, kvWriteBytes :: Integer
    } deriving (Eq, Show)

attentionCost :: Integer -> Integer -> Integer -> Integer -> Either String AttentionCost
attentionCost h kh d l
    | any (<=0) [h,kh,d,l] || h `mod` kh /= 0 = Left "invalid attention geometry"
    | otherwise = Right (AttentionCost (2*h*d*l) (2*h*d*l)
        (8*kh*d*l) (8*h*d*l) (4*h*l) (8*kh*d))
