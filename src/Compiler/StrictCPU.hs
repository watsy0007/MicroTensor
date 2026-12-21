-- Opt-in numerical lowering for the exact Transformer scalar/row patterns.
-- Generic C and Metal lowering remain unchanged.
-- | Generate CPU implementations of selected strict floating-point kernels.
module Compiler.StrictCPU (emitStrictCPU) where
import Compiler.Kernel
import Compiler.C (emitC)
import qualified Tensor as T
import Data.List (nub)

emitStrictCPU :: [(Int,Int,Launch,[Int])] -> Either String String
emitStrictCPU entries = do
    bodies <- mapM lower entries
    return (emitC launches ++ unlines
        (["void mt_kernel_run(int64_t id, float *out, float **table, int64_t n, double eps) {", "  switch (id) {"] ++ bodies ++ ["  }", "}"]))
  where
    launches = [l | (_,_,l,_) <- entries]
    kernels = nub [k | Launch _ _ k <- launches]
    lower (kind,width,Launch _ _ k,keys) = do
        let slot key = length (takeWhile (/=key) keys)
            rd key ix = Read (slot key) ix
            x = rd 0 Linear
            y = rd 1 Linear
            one = rd 2 (Constant 0)
            divr = rd 3 (Constant 0)
            epsilon = rd 4 (Constant 0)
            ix = AddI (MulI Linear width) ReduceIndex
            v = rd 0 ix
            w = rd 1 (ModI Linear width)
            bin = Binary
            gate = Kernel (bin T.Mul (bin T.Div x (bin T.Add one (Unary T.Exp (Unary T.Neg x)))) y)
            norm = RowFusion ReduceSum width (bin T.Mul v v) (bin T.Mul w (bin T.Div x (Unary T.Sqrt (bin T.Add (bin T.Div Acc divr) epsilon))))
            a key = "table[" ++ show (slot key) ++ "]"
            ident = show (length (takeWhile (/=k) kernels))
            wrap lines' = unlines (["  case " ++ ident ++ ": {"] ++ lines' ++ ["    break;", "  }"])
        case kind of
            0 | k == Kernel (bin T.Add x y) && length keys == 2 -> return (wrap ["    mt_m61_run(id,out,table,n);"])
            1 | k == gate && length keys == 3 -> return (wrap
                ["    const float *g = " ++ a 0 ++ ", *u = " ++ a 1 ++ ";",
                 "    for (int64_t i=0;i<n;++i) {",
                 "      float a=g[i], e=expf(-fabsf(a));",
                 "      out[i]=(a>=0?a/(1+e):a*e/(1+e))*u[i];", "    }"])
            2 | k == norm && length keys == 4 -> return (wrap
                ["    const float *x = " ++ a 0 ++ ", *w = " ++ a 1 ++ ";",
                 "    for (int64_t h=0;h<n;++h) {",
                 "      int64_t base=h*" ++ show width ++ ";",
                 "      double acc=0;",
                 "      for (int64_t j=0;j<" ++ show width ++ ";++j) {",
                 "        double v=x[base+j]; acc+=v*v;", "      }",
                 "      float scale=(float)(1.0/sqrt(acc/" ++ show width ++ "+eps));",
                 "      for (int64_t j=0;j<" ++ show width ++ ";++j)",
                 "        out[base+j]=x[base+j]*scale*w[j];", "    }"])
            _ -> Left ("strict CPU pattern mismatch: " ++ show (kind,width,k,keys))
