module TestCost (testCost) where
import Compiler.Cost
import Compiler.Kernel
import qualified Tensor as T
import GGUF.Tensor (GGMLType(F32,Q8_0))
import Control.Monad (unless)

testCost :: IO ()
testCost = do
    let x = Read 0 Linear
        y = Read 1 Linear
        body = Binary T.Mul x y
        ep = Binary T.Div x Acc
        k = Launch 2 [0,1] (RowFusion ReduceSum 3 body ep)
    check "scalar" (scalarCost (Unary T.Exp body)) (Cost 1 1 8 0 0)
    check "acc" (scalarCost Acc) zeroCost
    check "repeated read" (scalarCost (Binary T.Add x x)) (Cost 1 0 8 0 0)
    check "elementwise" (kernelCost 6 (Kernel body)) (Right (Cost 6 0 48 24 1))
    check "reduction" (kernelCost 2 (Reduction ReduceMax 3 body)) (Right (Cost 12 0 48 8 1))
    check "row fusion" (launchCost k) (Right (Cost 12 6 72 24 1))
    check "plan" (planCost [k,k]) (Right (Cost 24 12 144 48 2))
    check "empty plan" (planCost []) (Right zeroCost)
    check "invalid extent" (kernelCost 0 (Kernel x)) (Left "invalid launch extent")
    check "invalid reduction" (kernelCost 2 (Reduction ReduceSum 0 x)) (Left "invalid reduction extent")
    check "large extent" (kernelCost maxBound (Reduction ReduceSum 2 x))
        (Right (Cost (2*n) 0 (8*n) (4*n) 1))
    check "f32" (matVecCost F32 4 32) (Right (MatVecCost 256 512 128 16))
    check "q8" (matVecCost Q8_0 4 32) (Right (MatVecCost 256 136 128 16))
    check "q8 alignment" (matVecCost Q8_0 4 33) (Left "unsupported matvec storage or alignment")
    check "gqa" (attentionCost 8 2 64 128) (Right (AttentionCost 131072 131072 131072 524288 4096 1024))
    check "mha" (attentionCost 2 2 4 3) (Right (AttentionCost 48 48 192 192 24 64))
    check "invalid gqa" (attentionCost 7 2 64 128) (Left "invalid attention geometry")
    check "zero kv heads" (attentionCost 8 0 64 128) (Left "invalid attention geometry")
    putStrLn "COMPILER COST: 18/18 PASS"
  where
    n = toInteger (maxBound :: Int)
    check name actual expected = unless (actual == expected)
        (error ("cost " ++ name ++ ": " ++ show actual ++ " /= " ++ show expected))
