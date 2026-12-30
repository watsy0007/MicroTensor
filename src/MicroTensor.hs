-- | Pure expressions for small, immutable array literals.
module MicroTensor
    ( Expr, Shape, scalar, vector, matrix, tensor
    , exp, log, sqrt, sum, mean, maximum, sumAll, meanAll
    , reshape, transpose, permute, expand, matmul, batchMatmul, (|@|), share, eval
    ) where

import Prelude hiding (exp, log, sqrt, sum, maximum)

import Tensor (Shape)
import Expr (Expr(..), lower, (|@|), exp, log, sqrt, sum, mean, maximum)
import qualified Expr as E
import CPU (runCPU)

scalar :: Float -> Expr
scalar = Lit

vector :: [Float] -> Expr
vector xs = tensor [length xs] xs

matrix :: [[Float]] -> Expr
matrix [] = InvalidE "matrix: expected at least one row"
matrix rows@(first:rest)
    | cols == 0 = InvalidE "matrix: empty row"
    | any (\row -> length row /= cols) rest = InvalidE "matrix: unequal row lengths"
    | otherwise = tensor [length rows,cols] (concat rows)
  where cols = length first

-- | Dimensions followed by flat row-major data. Tensor.input checks the size.
tensor :: Shape -> [Float] -> Expr
tensor = ArrayE

-- | Reduce all elements to shape []. A scalar is unchanged.
sumAll :: Expr -> Expr
sumAll = SumAllE

-- | Average over all elements, preserving a scalar unchanged.
meanAll :: Expr -> Expr
meanAll = MeanAllE

reshape, expand :: Shape -> Expr -> Expr
reshape = E.reshapeE
expand = E.expandE

permute :: [Int] -> Expr -> Expr
permute = E.permuteE

transpose :: Expr -> Expr
transpose = E.transposeE

-- | Contract the last axis with a vector or the first axis of a matrix.
-- A vector on the right drops the contracted axis. Two vectors yield [].
matmul :: Expr -> Expr -> Expr
matmul = (|@|)

-- | [...,m,k] times [...,k,n] with identical leading dimensions.
batchMatmul :: Expr -> Expr -> Expr
batchMatmul = BatchMatMulE

-- | Lower the first expression once. Its handle is local to the continuation.
-- This is a strict binding at graph construction time, even if unused.
share :: Expr -> (Expr -> Expr) -> Expr
share = ShareE

-- | Reference CPU evaluation. A scalar result has one element.
eval :: Expr -> IO (Either String [Float])
eval = runCPU . lower
