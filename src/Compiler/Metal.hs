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
