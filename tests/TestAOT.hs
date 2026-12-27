module TestAOT where

import AOTCases (cases, programs)
import qualified CompileContract as Contract
import Control.Monad (unless)
import Data.List (isPrefixOf)
import qualified MicroTensor as M
import qualified MicroTensor.Compile as C
import qualified MicroTensor.Compile.AOT as A
import qualified MicroTensor.Compile.GeneratedCPU as G
import ValidateM10 (dims, samples)

check ((name,f),p) = do
    let ref = either error id (C.compile dims f)
        near a b = a == b || abs (a-b) <= 2e-5
        plain = name `elem` ["identity","constant","view","matmul"]
    unless (A.outputShape p == C.outputShape ref && (A.launchCount p == 0) == plain)
        (error (name ++ " plan mismatch"))
    linked <- G.linked p
    unless linked (error (name ++ " missing kernel"))
    G.withSession p $ \s -> do
        let trial xs = do
                a <- C.run ref xs
                b <- G.run s xs
                case (a,b) of
                    (Right x,Right y) | length x == length y && and (zipWith near x y) -> return ()
                    _ -> error (name ++ " " ++ show (a,b))
        trial (head samples)
        G.run s [] >>= \r -> unless (r == Left "compiled input size mismatch") (error "input accepted")
        trial (last samples)
        if name == "signed" then trial [0,negate 0,1,-1] else return ()
    putStrLn (name ++ " launches=" ++ show (A.launchCount p) ++ " PASS")

main = do
    Contract.shapes "AOT" A.compile A.inputShape A.outputShape
    let missing = either error id (A.compile dims (M.log . M.log . M.log))
        metal = A.emitMetal programs
        count prefix = length (filter (isPrefixOf prefix) (lines metal))
    found <- G.linked missing
    unless (not found) (error "unexpected linked kernel")
    unless (count "kernel void k" > 0 && count "  acc = simd_sum" > 0 &&
            count "  uint base =" > 0 && A.emitMetal (programs ++ programs) == metal)
        (error "invalid Metal source or duplicate kernels")
    mapM_ check (zip cases programs)
    putStrLn ("AOT Expr: " ++ show (length programs) ++ " PASS")
