module TestNativeCompile where

import MicroTensor
import qualified CompileContract as Contract
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile as C
import qualified MicroTensor.Compile.NativeCPU as N
import ValidateC31 (model)
import ValidateM10 (dims, samples, timed)
import Control.Monad (unless)
import System.CPUTime (getCPUTime)
import Data.List (sort)

ok (Right x) = x
ok (Left e) = error e
reject (Left _) = return ()
reject _ = error "expected failure"

check name shape f xs expected =
    N.withSession (ok (N.compile shape f)) $ \s -> do
        y <- N.run s xs
        unless (y == Right expected) (error (name ++ show y))
        putStrLn (name ++ " PASS")

ffn n pass = do
    let f = model "plain" pass n
        ref = ok (C.compile dims f)
        near x y = abs (x-y) <= 2e-5
        median ts = show (fromIntegral (sort ts !! 2) / 1e9 :: Double)
        ms t = show (fromIntegral t / 1e9 :: Double)
    start <- getCPUTime
    let program = ok (N.compile dims f)
    built <- program `seq` getCPUTime
    N.withSession program $ \s -> do
        ready <- getCPUTime
        let trial xs = do
                (a,x) <- timed (C.run ref xs)
                (b,y) <- timed (N.run s xs)
                unless (length x == length y && and (zipWith near x y))
                    (error (pass ++ " native FFN mismatch " ++ show (x,y)))
                return (a,b)
        (first,y) <- timed (N.run s (head samples))
        (_,x) <- timed (C.run ref (head samples))
        unless (length x == length y && and (zipWith near x y))
            (error "native cold run mismatch")
        times <- mapM trial (take 5 (cycle samples))
        putStrLn (unwords [pass,show n,ms (built-start),ms (ready-built),ms first,median (map fst times),median (map snd times)])

main :: IO ()
main = do
    Contract.shapes "native" N.compile N.inputShape N.outputShape
    reject (N.compile [0] id)
    reject (N.compile [2] transpose)
    check "identity" [2] id [1,2] [1,2]
    check "constant" [2] (const 7) [2,3] [7]
    check "transpose" [2,3] transpose [1..6] [1,4,2,5,3,6]
    check "reshape copy" dims (reshape [4] . transpose) [1..4] [1,3,2,4]
    check "broadcast" [2] (expand dims) [1,2] [1,2,1,2]
    check "signed zero" [] (\x -> 1/x) [negate 0] [negate (1/0)]
    check "second derivative" [] (grad (grad (\x -> x*x))) [3] [2]
    let p = ok (N.compile [2] (\x -> x + vector [1,2]))
        reuse s = do
            N.run s [1,2] >>= \r -> unless (r == Right [2,4]) (error "first input")
            N.run s [1] >>= reject
            N.run s [1,2,3] >>= reject
            Contract.oversized (N.run s)
            N.run s [3,4] >>= \r -> unless (r == Right [4,6]) (error "rebind")
    N.withSession p reuse
    N.withSession p reuse
    putStrLn "pass layers compile_ms setup_ms first_ms reference_ms native_ms"
    mapM_ (\n -> mapM_ (ffn n) ["forward","loss","grad"]) [1,4,8,16,32]
    putStrLn "Native CPU compile and reuse PASS"
