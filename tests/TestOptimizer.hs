module TestOptimizer (run) where

import Control.Monad (unless)
import Control.Exception (bracket)
import System.IO (openBinaryTempFile,hClose)
import System.Directory (removeFile)
import MicroTensor (sumAll)
import MicroTensor.Training

ok (Right x) = x
ok (Left e) = error e
reject (Left _) = return ()
reject _ = error "optimizer: expected rejection"

-- A linear objective supplies arbitrary gradients to a vector and a scalar.
-- The scalar name deliberately overlaps a diagnostic slot name.
program rule = compile rule [("w",[2]),("correction1",[])] [("g",[2]),("h",[])]
    (\v -> sumAll (v "w" * v "g") + v "correction1" * v "h")
initial = [("correction1",[0.5]),("w",[1,-2])]
batch [a,b,c] = [("h",[c]),("g",[a,b])]
batch _ = error "invalid test batch"

-- Independent scalar Double reference. Compute bias correction directly
-- from the accepted step number rather than the graph's recurrence.
type State = (Double,Double,Double)
reference :: Optimizer -> Int -> State -> Double -> State
reference rule t (w,m,v) g = case rule of
    SGD lr -> (w - d lr*g,0,0)
    Momentum lr mu -> let u = d mu*m + g in (w - d lr*u,u,0)
    Adam lr a b eps -> adam lr a b eps 0
    AdamW lr a b eps wd -> adam lr a b eps wd
  where
    d :: Float -> Double
    d = realToFrac
    adam lr a b eps wd =
        let u = d a*m + (1-d a)*g
            r = d b*v + (1-d b)*g*g
            direction = (u/(1-d a^t)) / (sqrt (r/(1-d b^t)) + d eps)
        in (w - d lr*(direction + d wd*w),u,r)

check :: Values -> [(String,[Double])] -> IO ()
check xs ys = unless (length xs == length ys && and (zipWith same xs ys))
    (error (show (xs,ys)))
  where
    same (k,a) (j,b) = k == j && length a == length b && and (zipWith close a b)
    close a b = abs (realToFrac a - b) < 5e-6 * (1 + abs b)

verify rule = do
    let p = ok (program rule)
        start = [(1,0,0),(-2,0,0),(0.5,0,0)]
        gradients = [[0,0,0],[1,-2,0.5],[-1,3,0],[0,0,-1],[2,1,4]]
        snapshot s t states = do
            let fields prefix xs = [(prefix ++ "w",take 2 xs),(prefix ++ "correction1",drop 2 xs)]
                ms = [m | (_,m,_) <- states]
                vs = [v | (_,_,v) <- states]
                corr x = [1 - (realToFrac x :: Double)^t]
                slots a b = [("correction1",corr a),("correction2",corr b)]
                    ++ fields "m/" ms ++ fields "v/" vs
            ws <- parameters s
            aux <- optimizerState s
            check ws (fields "" [w | (w,_,_) <- states])
            check aux (case rule of
                SGD _ -> []
                Momentum _ _ -> fields "velocity/" ms
                Adam _ a b _ -> slots a b
                AdamW _ a b _ _ -> slots a b)
        loop s t states gs = do
            snapshot s t states
            case gs of
                [] -> return states
                g:rest -> do
                    y <- step s (batch g)
                    check [("loss",[ok y])] [("loss",[sum (zipWith (\(w,_,_) x -> w*realToFrac x) states g)])]
                    let next = zipWith (reference rule (t+1)) states (map realToFrac g)
                    loop s (t+1) next rest
    result <- withSession p initial $ \s -> do
        current <- loop s 0 start gradients
        case rule of
            AdamW _ _ _ _ _ -> do
                -- Finite loss and weights, but g*g overflows FP32.
                before <- parameters s
                aux <- optimizerState s
                step s (batch [1e25,0,0]) >>= reject
                after <- parameters s
                aux' <- optimizerState s
                unless (before == after && aux == aux') (error "partial commit")
                _ <- loop s (length gradients) current [[0,1,0]]
                return ()
            _ -> return ()
    ok result `seq` return ()
    fresh <- withSession p initial (\s -> snapshot s 0 start)
    ok fresh `seq` putStrLn (show rule ++ " trajectory PASS")

run :: IO ()
run = do
    mapM_ checkpoint [SGD 0.1,Momentum 0.1 0.8,Adam 0.01 0.9 0.999 1e-8,AdamW 0.1 0.5 0.75 0.01 0.2]
    mapM_ (reject . program)
        [SGD (1/0),Momentum 1 1,Momentum 1 (-0.1),Adam 1 0 1 1,
         Adam 1 (0/0) 0 1,Adam 1 0 0 0,AdamW 1 0 0 1 (-1),AdamW 1 0 0 1 (1/0)]
    mapM_ verify [SGD 0.1,Momentum 0.1 0.8,Adam 0.01 0.9 0.999 1e-8,
                  AdamW 0.1 0.5 0.75 0.01 0.2,AdamW 0.01 0 0 1e-8 0]

checkpoint :: Optimizer -> IO ()
checkpoint rule = bracket create removeFile $ \path -> do
    let p = ok (program rule)
        save s n = do
            r <- saveCheckpoint s path "test-v1"
            unless (ok r == n) (error "checkpoint step")
        readState s = do
            w <- parameters s
            aux <- optimizerState s
            return (w,aux)
        advance s = do
            r <- step s (batch [1,2,-1])
            ok r `seq` readState s
    result <- withSession p initial $ \s -> do
        _ <- advance s
        step s (batch [0/0,0,0]) >>= reject
        save s 1
        advance s
    resumed <- withSession p initial $ \s -> do
        restoreCheckpoint s path "wrong" >>= reject
        n <- restoreCheckpoint s path "test-v1"
        unless (ok n == 1) (error "restore step")
        actual <- advance s
        unless (actual == ok result) (error "restore trajectory")
        appendFile path "!"
        restoreCheckpoint s path "test-v1" >>= reject
        live <- readState s
        unless (live == actual) (error "corrupt restore changed state")
        save s 2
    ok resumed `seq` return ()
    mismatch <- withSession (ok (program (SGD 0.66))) initial $ \s ->
        restoreCheckpoint s path "test-v1" >>= reject
    ok mismatch `seq` putStrLn (show rule ++ " checkpoint PASS")
  where
    create = do
        (path,h) <- openBinaryTempFile "build" "training.tmp"
        hClose h
        return path
