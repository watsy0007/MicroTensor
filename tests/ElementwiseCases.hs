module ElementwiseCases where
import Tensor
import Expr (Expr(..), lower)
import qualified NN
import qualified StorageCPU as S

cases :: [(String, Graph Tensor)]
cases = [("scalar", do a <- scalar 2; lower (Ref a * 3 + 1)),
         ("broadcast", do a <- input [2,3] [1..6]; b <- input [3] [10,20,30]; lower ((Ref a + Ref b)*2)),
         ("transpose", do a <- input [2,3] [1..6] >>= transpose; lower (Ref a * 2)),
         ("slice", do a <- input [3,4] [1..12] >>= slice 0 1 2; lower (Ref a + 1)),
         ("shared", do a <- input [3] [1..3]; b <- add a a; lower (Ref b * Ref b + Ref b)),
         ("swiglu", swiglu 4097), ("large", swiglu 262144),
         ("softmax", do a <- input [2,3] [1..6]; NN.softmax (-1) a),
         ("rmsnorm", do a <- input [2,3] [1..6]; w <- fill [3] 1; NN.rmsnorm 0.00001 w a)]
  where
    swiglu n = do a <- fill [n] 0.7; b <- fill [n] 1.2; lower (NN.swigluE (Ref a) (Ref b))

plans :: [(String,S.Plan)]
plans = [(name, either error id (S.compile g)) | (name,g) <- cases]
