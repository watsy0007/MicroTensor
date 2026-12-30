module TestFunctionalAttention (run) where

import Control.Monad (unless)
import qualified Attention as A
import qualified CPU
import qualified Tensor as T
import MicroTensor (eval, tensor, sumAll, meanAll)
import MicroTensor.NN (rope, causalAttention, selfAttention)
import MicroTensor.Training

ok (Right x) = x
ok (Left e) = error e
reject (Left _) = return ()
reject _ = error "invalid attention accepted"

close xs ys = length xs == length ys && and (zipWith (\x y -> abs (x-y) < 2e-6) xs ys)
samples n offset = [fromIntegral ((i*7+offset) `mod` 19-9) / 13 | i <- [0..n-1]]

weights j = [("q",[4,4]),("k",[j*2,4]),("v",[j*2,4]),("o",[4,4])]
initial j = [(name,samples (T.numel s) i) | ((name,s),i) <- zip (weights j) [1..]]
model j get = selfAttention 10000 2 j (get "q") (get "k") (get "v") (get "o") (get "x")

-- Independent sequence-at-a-time implementation using broadcast reductions.
reference j ws xs = do
    out <- CPU.runCPU $ do
        tensors <- mapM (\((_,dims),(_,values)) -> T.input dims values) (zip (weights j) ws)
        let [q,k,v,o] = tensors
        x <- T.input [3,4] xs
        A.selfAttention 10000 2 j q k v o x
    return (ok out)

parity j = do
    let xs = samples 24 6
        ws = initial j
        run values = forward (weights j) [("x",[2,3,4])] (model j) ws [("x",values)]
    expected <- mapM (reference j ws) [take 12 xs,drop 12 xs]
    result <- run xs
    let (dims,ys) = ok result
    unless (dims == [2,3,4] && close ys (concat expected)) (error ("attention parity " ++ show ys))
    changed <- run (take 8 xs ++ [3,4,5,6] ++ drop 12 xs)
    let zs = snd (ok changed)
    unless (take 8 ys == take 8 zs && drop 12 ys == drop 12 zs && ys /= zs)
        (error "future token or batch leakage")

gradients = do
    let ps = weights 1 ++ [("x",[1,3,4])]
        values = initial 1 ++ [("x",samples 12 6)]
        seed = samples 12 9
        objective get = sumAll (model 1 get * tensor [1,3,4] seed)
        score vs = do
            ys <- reference 1 (take 4 vs) (snd (last vs))
            return (sum (zipWith (*) ys seed))
        perturb name i delta =
            [(k,if k == name then take i xs ++ [xs !! i + delta] ++ drop (i+1) xs
                 else xs) | (k,xs) <- values]
        difference (name,i,g) = do
            hi <- score (perturb name i 0.005)
            lo <- score (perturb name i (-0.005))
            let err = abs (g-(hi-lo)/0.01)
            unless (err < 1e-4) (error (show (name,i,g,err)))
            return err
    let prefix get = sumAll (model 1 get * tensor [1,3,4] (take 8 seed ++ replicate 4 0))
    prefixResult <- valueAndGrad ps [] prefix values []
    let dx = snd (last (snd (ok prefixResult)))
    unless (any (/=0) (take 8 dx) && drop 8 dx == replicate 4 0)
        (error "future input received a gradient")
    result <- valueAndGrad ps [] objective values []
    let (y,ds) = ok result
    expected <- score values
    unless (close [y] [expected] && map (length . snd) ds == map (T.numel . snd) ps)
        (error "attention gradient shape or loss")
    errors <- mapM difference [(k,i,g) | (k,gs) <- ds, (i,g) <- zip [0..] gs]
    putStrLn ("Attention gradients " ++ show (length errors) ++ " max_abs=" ++ show (maximum errors))

run = do
    let x = tensor [1,1,1,4] [1,0,2,0]
        z = tensor [1,1,2,1] [100,100]
        v = tensor [1,1,2,1] [3,7]
    rotated <- eval (rope 10000 1 x)
    unless (close (ok rotated) [cos 1,sin 1,2*cos 0.01,2*sin 0.01]) (error "RoPE pairs")
    stable <- eval (causalAttention z z v)
    unless (ok stable == [3,5]) (error "masked softmax")
    eval (rope 0 0 x) >>= reject
    eval (rope 10000 (-1) x) >>= reject
    eval (rope 10000 0 v) >>= reject
    eval (causalAttention z z x) >>= reject
    eval (selfAttention 10000 2 3 x x x x (tensor [1,1,4] [1..4])) >>= reject
    mapM_ parity [1,2]
    gradients
    let loss get = meanAll (model 1 get)
        program = ok (compileSGD 0.01 (weights 1) [("x",[1,3,4])] loss)
        batch = [("x",samples 12 6)]
    result <- withSession program (initial 1) $ \session -> do
        first <- step session batch
        second <- step session batch
        unless (ok second < ok first) (error "attention SGD")
    ok result `seq` putStrLn "Functional attention PASS"
