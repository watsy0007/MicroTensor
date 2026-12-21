-- | Emit Metal kernels from the shared scalar/index IR.
module Compiler.Metal (emitMetal) where
import Compiler.Kernel
import Compiler.C (scalar, arity)
import Data.List (nub, intercalate)
emitMetal :: [Launch] -> String
emitMetal ls = unlines (["#include <metal_stdlib>", "using namespace metal;"] ++ concat [emit i k | (i,k) <- zip [0::Int ..] (nub [k | Launch _ _ k <- ls])])
  where
    emit i (Kernel body) =
        ["kernel void k" ++ show i ++ "(" ++ intercalate ", " (["device float *out [[buffer(0)]]"] ++
         ["device const float *a" ++ show j ++ " [[buffer(" ++ show (j+1) ++ ")]]" | j <- [0..arity body-1]] ++
         ["constant uint &n [[buffer(" ++ show (arity body+1) ++ ")]]", "uint i [[thread_position_in_grid]]"]) ++ ") {",
         "  if (i < n) out[i] = " ++ scalar True body ++ ";", "}"]
    emit i (Reduction op d body) =
        ["kernel void k" ++ show i ++ "(" ++ intercalate ", " (["device float *out [[buffer(0)]]"] ++
         ["device const float *a" ++ show j ++ " [[buffer(" ++ show (j+1) ++ ")]]" | j <- [0..arity body-1]] ++
         ["constant uint &n [[buffer(" ++ show (arity body+1) ++ ")]]", "uint i [[threadgroup_position_in_grid]]", "uint lane [[thread_index_in_simdgroup]]", "uint width [[threads_per_simdgroup]]"]) ++ ") {",
         "  if (i >= n) return;",
         "  float acc = " ++ (if op == ReduceSum then "0.0f" else "-INFINITY") ++ ";",
         "  for (uint j = lane; j < " ++ show d ++ "; j += width) {",
         "    float v = " ++ scalar True body ++ ";",
         if op == ReduceSum then "    acc += v;" else "    acc = max(acc, v);",
         "  }", "  acc = " ++ (if op == ReduceSum then "simd_sum" else "simd_max") ++ "(acc);",
         "  if (lane == 0) out[i] = acc;", "}"]
    emit k (RowFusion op d body ep) =
        ["kernel void k" ++ show k ++ "(" ++ intercalate ", " (["device float *out [[buffer(0)]]"] ++
         ["device const float *a" ++ show j ++ " [[buffer(" ++ show (j+1) ++ ")]]" | j <- [0..max (arity body) (arity ep)-1]] ++
         ["constant uint &n [[buffer(" ++ show (max (arity body) (arity ep)+1) ++ ")]]", "uint i [[threadgroup_position_in_grid]]", "uint lane [[thread_index_in_simdgroup]]", "uint width [[threads_per_simdgroup]]"]) ++ ") {",
         "  if (i >= n) return;",
         "  float acc = " ++ (if op == ReduceSum then "0.0f" else "-INFINITY") ++ ";",
         "  for (uint j = lane; j < " ++ show d ++ "; j += width) {",
         "    float v = " ++ scalar True body ++ ";",
         if op == ReduceSum then "    acc += v;" else "    acc = max(acc, v);",
         "  }", "  acc = " ++ (if op == ReduceSum then "simd_sum" else "simd_max") ++ "(acc);",
         "  uint base = i * " ++ show d ++ ";",
         "  for (uint j = lane; j < " ++ show d ++ "; j += width) {",
         "    uint i = base + j;", "    out[i] = " ++ scalar True ep ++ ";", "  }", "}"]
