-- Test-only launch metadata for the exact C/MSL table emitted by test-aot.
module MetalCases (manifest) where

import Compiler.AOT (Program(..), launches)
import Compiler.Kernel (Launch(..), Kernel(..), uniqueKernels)
import Runtime.Plan (Plan(..), View(..))
import Data.List (intercalate)

manifest :: [Program] -> String
manifest ps = unlines (concatMap entries ps)
  where
    kernels = uniqueKernels (concatMap launches ps)
    entries (Program _ _ (Plan _ _ env _ _) ks) = map entry ks
      where
        size i = case lookup i env of
            Just (View _ _ dims steps) -> 1 + sum (zipWith (\d s -> (d-1)*s) dims steps)
            Nothing -> error "missing test view"
        entry (Launch n ids k) =
            let number = length (takeWhile (/= k) kernels)
                (row,out) = case k of
                    Kernel _ -> (0,n)
                    Reduction _ _ _ -> (1,n)
                    RowFusion _ width _ _ -> (1,n*width)
                fields = [number,row,n,out,length ids]
            in "{" ++ intercalate "," (map show fields) ++ ",{" ++
               intercalate "," (map (show . size) ids) ++ "}},"
