module TestClassification (run) where

import Control.Monad (unless, replicateM)
import MicroTensor (tensor, eval, sumAll, vector)
import MicroTensor.NN (crossEntropy, linear, silu, softmax, logSoftmax)
import qualified MicroTensor.Autodiff as AD
import MicroTensor.Training

ok (Right x) = x
ok (Left e) = error e
check name condition = unless condition (error name)

-- Dense labels. The four examples are the complete XOR truth table.
ps, inputs :: Schema
ps = [("w1",[4,2]),("b1",[4]),("w2",[2,4]),("b2",[2])]
inputs = [("x",[4,2]),("y",[4,2])]

initial, batch :: Values
initial =
    [ ("w1",[0.3,-0.6,0.7,0.2,-0.4,0.5,-0.8,-0.3])
    , ("b1",replicate 4 0)
    , ("w2",[0.4,-0.2,0.1,0.3,-0.5,0.6,-0.3,0.2])
    , ("b2",[0,0]) ]
batch = [("x",[0,0,0,1,1,0,1,1]),("y",[1,0,0,1,0,1,1,0])]

model, loss :: Loss
model v =
    let h = silu (linear (v "w1") (v "x") + v "b1")
    in linear (v "w2") h + v "b2"
loss v = crossEntropy (model v) (v "y")

-- Independent reference CPU forward passes, without native planning or AD.
reference weights f = eval (f get)
  where
    get k = case (lookup k (ps ++ inputs),lookup k (weights ++ batch)) of
        (Just s,Just xs) -> tensor s xs
        _ -> error k

finiteDifferences = do
    pair <- valueAndGrad ps inputs loss initial batch
    let (y,ds) = ok pair
        eps = 0.01
        perturb key i delta =
            [(k,if k == key then take i xs ++ [xs !! i + delta] ++ drop (i+1) xs
                else xs) | (k,xs) <- initial]
        forward ws = fmap (head . ok) (reference ws loss)
        compareAt (key,i,d) = do
            hi <- forward (perturb key i eps)
            lo <- forward (perturb key i (-eps))
            let err = abs (d - (hi-lo)/(2*eps))
            check (show (key,i,d,err)) (err < 1e-4)
            return err
    ref <- forward initial
    check "native loss" (abs (ref-y) < 1e-6)
    errors <- mapM compareAt [(k,i,d) | (k,gs) <- ds, (i,d) <- zip [0..] gs]
    check "all parameters" (length errors == 22)
    putStrLn ("MLP gradients 22/22 max_abs=" ++ show (maximum errors))

stability = do
    let ce v = crossEntropy (v "z") (v "t")
        evaluate zs = valueAndGrad [("z",[2,2])] [("t",[2,2])] ce
            [("z",zs)] [("t",[0,1,1,0])]
    a <- evaluate [10000,-10000,10000,10000]
    b <- evaluate [0,-20000,0,0]
    let (y,ds) = ok a
    check (show a) (a == b && abs (y - (20000 + log 2)/2) < 0.002 &&
                    ds == [("z",[0.5,-0.5,-0.25,0.25])])
    case compileSGD 1 [("z",[2,2])] [("t",[2])] ce of
        Left _ -> return ()
        Right _ -> error "broadcast labels"
    let weighted f z = sumAll (f 0 z * vector [1,0])
    g <- AD.valueAndGrad (weighted softmax) (vector [5,5])
    l <- AD.valueAndGrad (weighted logSoftmax) (vector [5,5])
    check "softmax tie" (ok g == (0.5,[0.25,-0.25]))
    check "logSoftmax tie" (snd (ok l) == [0.5,-0.5])
    putStrLn "Classification stability PASS"

run :: IO ()
run = do
    stability
    finiteDifferences
    mapM_ parity [Adam 0.002 0.9 0.999 1e-8,AdamW 0.05 0.9 0.999 1e-8 0.01]
    train (SGD 1)
    train (AdamW 0.05 0.9 0.999 1e-8 0.01)

train :: Optimizer -> IO ()
train rule = do
    result <- withSession (ok (compile rule ps inputs loss)) initial $ \s -> do
        losses <- replicateM 160 (step s batch)
        ws <- parameters s
        final <- reference ws loss
        scores <- reference ws (\v -> softmax (-1) (model v))
        let start = ok (head losses)
            end = head (ok final)
            probs = [ok scores !! i | i <- [1,3,5,7]]
            valid (Right _) = True
            valid _ = False
        check (show rule ++ " convergence") (all valid losses && start > 0.6 && end < 0.01)
        check (show probs) (map (>0.5) probs == [False,True,True,False])
        putStrLn (show rule ++ " XOR 4/4 PASS steps=160 loss=" ++ show (start,end) ++ " p1=" ++ show probs)
    ok result `seq` return ()

parity :: Optimizer -> IO ()
parity rule = do
    let fast = ok (compile rule ps inputs loss)
        separate = ok (compileSeparate rule ps inputs loss)
        ref = ok (compileReference rule ps inputs loss)
        trajectory p = withSession p initial $ \s -> do
            ys <- replicateM 10 (step s batch)
            ws <- parameters s
            slots <- optimizerState s
            return (map ok ys,ws,slots)
    check "adaptive dispatch" (lookup "optimizer.specialized" (inspect fast) == Just 12)
    check "multi-output dispatch" (lookup "optimizer.multi_output" (inspect fast) == Just 4)
    check "separate dispatch" (lookup "optimizer.multi_output" (inspect separate) == Just 0)
    c <- trajectory separate
    a <- trajectory ref
    b <- trajectory fast
    check "adaptive parity" (ok a == ok b && ok b == ok c)
    putStrLn (show rule ++ " native parity PASS")
