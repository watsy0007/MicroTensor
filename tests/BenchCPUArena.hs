module BenchCPUArena where

import qualified MicroTensor.Compile as C
import ValidateC31 (model)
import ValidateM10 (samples, timed)
import Data.List (sort)
import System.CPUTime (getCPUTime)
import Control.Monad (unless)

ms :: Integer -> String
ms t = show (fromIntegral t / 1e9 :: Double)

build compile dims f = do
    start <- getCPUTime
    case compile dims f of
        Left e -> error e
        Right p -> do
            end <- C.arenaElements p `seq` getCPUTime
            return (p,ms (end-start))

pair p q xs = do
    (a,x) <- timed (C.run p xs)
    (b,y) <- timed (C.run q xs)
    unless (x == y) (error "CPU arena output mismatch")
    return (a,b)

measure rows n pass = do
    let dims = [rows,2]
        label = pass ++ "-" ++ show rows ++ "x" ++ show n
        inputs = map (take (2*rows) . cycle) samples
        median ts = ms (sort ts !! (length ts `div` 2))
    (p,base) <- build C.compile dims (model "plain" pass n)
    (q,arena) <- build C.compileArena dims (model "plain" pass n)
    let trial (first,xs) = if first then pair p q xs else do
            (b,a) <- pair q p xs
            return (a,b)
    _ <- pair p q (head inputs)
    times <- mapM trial (take 7 (zip (cycle [True,False,False,True]) (cycle inputs)))
    case C.arenaElements q of
        Just k -> putStrLn (unwords [label,show (4*k),base,arena,
                                    median (map fst times),median (map snd times)])
        Nothing -> error "missing CPU arena"

main :: IO ()
main = do
    putStrLn "case arena_B base_compile_ms arena_compile_ms base_run_ms arena_run_ms"
    mapM_ (\n -> mapM_ (measure 2 n) ["forward","loss","grad"]) [4,16,32]
    mapM_ (measure 128 4) ["forward","grad"]
    putStrLn "CPU arena parity PASS"
