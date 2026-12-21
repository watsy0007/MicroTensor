-- | Emit C kernels and their lookup/dispatch table. Kernel keys use the structural representation of the IR.
module Compiler.C (emitC, kernelKey, scalar, arity) where
import Compiler.Kernel
import qualified Tensor as T
import Data.List (nub)
kernelKey :: Launch -> String
kernelKey (Launch _ _ k) = show k
arity Acc = 0
arity (Read a _) = a+1
arity (Unary _ a) = arity a
arity (Binary _ a b) = max (arity a) (arity b)
emitC :: [Launch] -> String
emitC ls = unlines $ ["#include <stdint.h>", "#include <math.h>", "#include <string.h>"] ++
    concat [function i k | (i,k) <- numbered] ++
    ["int64_t mt_m61_find(const char *key) {"] ++
    ["  if (strcmp(key, " ++ show (show k) ++ ") == 0) return " ++ show i ++ ";" | (i,k) <- numbered] ++
    ["  return -1;", "}", "void mt_m61_run(int64_t id, float *out, float **table, int64_t n) {", "  switch (id) {"] ++
    ["  case " ++ show i ++ ": k" ++ show i ++ "(out, table, n); break;" | (i,_) <- numbered] ++ ["  }", "}"]
  where
    numbered = zip [0::Int ..] (nub [k | Launch _ _ k <- ls])
    function i (Kernel body) =
        ["static void k" ++ show i ++ "(float *out, float **table, int64_t n) {"] ++
        ["  const float *a" ++ show j ++ " = table[" ++ show j ++ "];" | j <- [0..arity body-1]] ++
        ["  for (int64_t i = 0; i < n; ++i)", "    out[i] = " ++ scalar False body ++ ";", "}"]
    function i (Reduction op d body) =
        ["static void k" ++ show i ++ "(float *out, float **table, int64_t n) {"] ++
        ["  const float *a" ++ show j ++ " = table[" ++ show j ++ "];" | j <- [0..arity body-1]] ++
        ["  for (int64_t i = 0; i < n; ++i) {",
         "    float acc = " ++ (if op == ReduceSum then "0.0f" else "-INFINITY") ++ ";",
         "    for (int64_t j = 0; j < " ++ show d ++ "; ++j) {",
         "      float v = " ++ scalar False body ++ ";",
         if op == ReduceSum then "      acc += v;" else "      acc = fmaxf(acc, v);",
         "    }", "    out[i] = acc;", "  }", "}"]
    function k (RowFusion op d body ep) =
        ["static void k" ++ show k ++ "(float *out, float **table, int64_t n) {"] ++
        ["  const float *a" ++ show j ++ " = table[" ++ show j ++ "];" | j <- [0..max (arity body) (arity ep)-1]] ++
        ["  for (int64_t i = 0; i < n; ++i) {",
         "    float acc = " ++ (if op == ReduceSum then "0.0f" else "-INFINITY") ++ ";",
         "    for (int64_t j = 0; j < " ++ show d ++ "; ++j) {",
         "      float v = " ++ scalar False body ++ ";",
         if op == ReduceSum then "      acc += v;" else "      acc = fmaxf(acc, v);",
         "    }", "    int64_t base = i * " ++ show d ++ ";",
         "    for (int64_t j = 0; j < " ++ show d ++ "; ++j) {",
         "      int64_t i = base + j;", "      out[i] = " ++ scalar False ep ++ ";", "    }", "  }", "}"]

scalar _ Acc = "acc"
scalar metal (Read a ix) = "a" ++ show a ++ "[" ++ index ix ++ "]"
scalar metal (Unary T.Neg a) = "(-" ++ scalar metal a ++ ")"
scalar metal (Unary u a) = (case u of T.Exp -> if metal then "exp" else "expf"; T.Log -> if metal then "log" else "logf"; T.Sqrt -> if metal then "sqrt" else "sqrtf"; T.Neg -> error "neg") ++ "(" ++ scalar metal a ++ ")"
scalar metal (Binary b a c) = "(" ++ scalar metal a ++ (case b of T.Add -> "+"; T.Sub -> "-"; T.Mul -> "*"; T.Div -> "/") ++ scalar metal c ++ ")"
index Linear = "i"
index ReduceIndex = "j"
index (Constant n) = show n
index (AddI a b) = "(" ++ index a ++ "+" ++ index b ++ ")"
index (MulI a n) = "(" ++ index a ++ "*" ++ show n ++ ")"
index (DivI a n) = "(" ++ index a ++ "/" ++ show n ++ ")"
index (ModI a n) = "(" ++ index a ++ "%" ++ show n ++ ")"
