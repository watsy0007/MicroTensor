module Compiler.C (emitC, kernelKey) where
import Compiler.Kernel
import qualified Tensor as T

kernelKey :: Kernel -> String
kernelKey = show

emitC :: [Kernel] -> String
emitC ks = unlines $ ["#include <stdint.h>", "#include <math.h>", "#include <string.h>"] ++
    concat [function i k | (i,k) <- numbered] ++
    ["int64_t mt_m61_find(const char *key) {"] ++
    ["  if (strcmp(key, " ++ show (kernelKey k) ++ ") == 0) return " ++ show i ++ ";" | (i,k) <- numbered] ++
    ["  return -1;", "}", "void mt_m61_run(int64_t id, float *out, float **table) {", "  switch (id) {"] ++
    ["  case " ++ show i ++ ": k" ++ show i ++ "(out, table); break;" | (i,_) <- numbered] ++ ["  }", "}"]
  where
    numbered = zip [0::Int ..] ks
    function i (Kernel n slots body) =
        ["static void k" ++ show i ++ "(float *out, float **table) {"] ++
        ["  const float *a" ++ show j ++ " = table[" ++ show a ++ "];" | (j,a) <- zip [0::Int ..] slots] ++
        ["  for (int64_t i = 0; i < " ++ show n ++ "; ++i)", "    out[i] = " ++ scalar body ++ ";", "}"]
    scalar (Read a ix) = "a" ++ show a ++ "[" ++ index ix ++ "]"
    scalar (Unary T.Neg a) = "(-" ++ scalar a ++ ")"
    scalar (Unary u a) = (case u of T.Exp -> "expf"; T.Log -> "logf"; T.Sqrt -> "sqrtf"; T.Neg -> error "neg") ++ "(" ++ scalar a ++ ")"
    scalar (Binary b a c) = "(" ++ scalar a ++ (case b of T.Add -> "+"; T.Sub -> "-"; T.Mul -> "*"; T.Div -> "/") ++ scalar c ++ ")"
    index Linear = "i"
    index (Constant n) = show n
    index (AddI a b) = "(" ++ index a ++ "+" ++ index b ++ ")"
    index (MulI a n) = "(" ++ index a ++ "*" ++ show n ++ ")"
    index (DivI a n) = "(" ++ index a ++ "/" ++ show n ++ ")"
    index (ModI a n) = "(" ++ index a ++ "%" ++ show n ++ ")"
