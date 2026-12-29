{-# LANGUAGE ForeignFunctionInterface #-}
module TrainMNIST where

import Control.Exception (bracket)
import Control.Monad (unless, foldM)
import Data.Int (Int64)
import Foreign.C.String (CString, withCString)
import Foreign.Ptr (Ptr, nullPtr)
import System.Environment (getArgs)
import System.IO (hFlush,stdout)
import MicroTensor (tensor)
import MicroTensor.NN (linear, silu, crossEntropy)
import MicroTensor.Training
import qualified StorageCPU as S
import Tensor (external)
import Expr (Expr(Ref), lower)

foreign import ccall "mt_mnist_open" openData :: CString -> CString -> Int64 -> IO (Ptr ())
foreign import ccall "mt_mnist_close" closeData :: Ptr () -> IO ()
foreign import ccall "mt_mnist_order" order :: Ptr () -> Int64 -> IO ()
foreign import ccall "mt_mnist_batch" gather :: Ptr () -> Int64 -> Int64 -> Ptr Float -> Ptr Float -> IO Int64
foreign import ccall "mt455_now_ns" now :: IO Int64
foreign import ccall "mt455_peak_rss" peak :: IO Int64

foreign import ccall "mt_training_shape" setShape :: Int64 -> Int64 -> IO Int64

inputs :: Int -> Schema
inputs size = [("x",[size,784]),("y",[size,10])]

withData root split count action =
    let path suffix = root ++ "/" ++ split ++ "-" ++ suffix ++ "-ubyte"
    in withCString (path "images-idx3") $ \x -> withCString (path "labels-idx1") $ \y ->
        bracket (openData x y (fromIntegral count)) closeData $ \d -> do
            unless (d /= nullPtr) (error ("missing or invalid MNIST IDX pair: " ++ split))
            action d

load size d start x y = S.withPtr x (size*784) $ \a -> S.withPtr y (size*10) $ \b -> do
    ok <- gather d (fromIntegral start) (fromIntegral size) a b
    unless (ok == 1) (error "MNIST batch bounds")

model :: String -> Loss
model "linear" v = linear (v "w") (v "x") + v "b"
model "mlp" v =
    let h = silu (linear (v "w1") (v "x") + v "b1")
    in linear (v "w2") h + v "b2"
model "mlp-adamw" v = model "mlp" v
model _ _ = error "invalid model"

-- Deterministic Xavier uniform initialization, generated only at startup.
matrix :: Int -> Int -> Int -> [Float]
matrix seed rows cols =
    let bound = sqrt (6 / fromIntegral (rows + cols))
        next x = (48271*x) `mod` 2147483647
    in take (rows*cols) [bound*(2*fromIntegral x/2147483647 - 1) | x <- tail (iterate next seed)]

config :: Int -> String -> (Optimizer,Schema,Values)
config _ "linear" = (SGD 0.25,[("w",[10,784]),("b",[10])],
    [("w",replicate 7840 0),("b",replicate 10 0)])
config width "mlp" = (Adam 0.002 0.9 0.999 1e-8,
    [("w1",[width,784]),("b1",[width]),("w2",[10,width]),("b2",[10])],
    [("w1",matrix 23 width 784),("b1",replicate width 0),
     ("w2",matrix 47 10 width),("b2",replicate 10 0)])
config width "mlp-adamw" = let (_,ps,ws) = config width "mlp"
                     in (AdamW 0.002 0.9 0.999 1e-8 0.01,ps,ws)
config _ _ = error "expected linear, mlp or mlp-adamw"

require (Left e) = error e
require (Right x) = x
report msg = putStrLn msg >> hFlush stdout

batches :: Int -> Int
batches size = 60000 `div` size

epoch size d x y session i first endBatch = do
    t <- now
    order d (fromIntegral (12345+i))
    let train acc offset = do
            load size d offset x y
            r <- stepBuffers session [("x",x),("y",y)]
            let total = acc + realToFrac (require r) :: Double
            total `seq` return total
    let count = endBatch-first
    total <- foldM train 0 [first*size,(first+1)*size..(endBatch-1)*size]
    end <- now
    let seconds = fromIntegral (end-t)/1e9 :: Double
    report ("epoch=" ++ show i ++ " loss=" ++ show (total/fromIntegral count) ++
        " seconds=" ++ show seconds ++ " images_s=" ++ show (fromIntegral (size*count)/seconds) ++
        " batches=" ++ show count)

-- A separate forward-only plan uses the final snapshot. Test labels never
-- enter the model and no optimizer state is retained during evaluation.
evaluate size root name ps ws x y = withData root "t10k" (10000::Int) $ \d -> do
    let plan = S.compile $ do
            input <- external [size,784] 0
            let get "x" = Ref input
                get k = case (lookup k ps,lookup k ws) of
                    (Just dims,Just xs) -> tensor dims xs
                    _ -> error k
            lower (model name get)
        hits [] [] = 0 :: Int
        hits scores labels =
            let (row,rest) = splitAt 10 scores
                (target,more) = splitAt 10 labels
                best = snd (maximum (zip row [0..]))
            in if length row /= 10 || length target /= 10 || any (\z -> isNaN z || isInfinite z) row
               then error "invalid logits"
               else (if target !! best == 1 then 1 else 0) + hits rest more
    S.withPersistentBindings (require plan) [(0,x)] $ \predict -> do
        let test acc offset = do
                load size d offset x y
                scores <- S.runPersistent predict
                labels <- S.readBuffer y (size*10)
                let total = acc + hits scores labels
                total `seq` return total
        foldM test 0 [0,size..10000-size]

-- The seed schedule and batch size are part of the checkpoint contract.
data Options = Options (Maybe FilePath) (Maybe FilePath) (Maybe Int)

options opts [] = opts
options (Options Nothing dst limit) ("--resume":path:xs) =
    options (Options (Just path) dst limit) xs
options (Options src Nothing limit) ("--save":path:xs) =
    options (Options src (Just path) limit) xs
options (Options src dst Nothing) ("--stop-step":n:xs) =
    case reads n of
        [(k,"")] | k > 0 -> options (Options src dst (Just k)) xs
        _ -> error "expected positive stop step"
options _ _ = error "unknown or repeated option"

trainTo size d x y session name epochs (Options src dst limit) = do
    let count = batches size
        tag = checkpointTag name
        target = epochs*count
        stop = maybe target id limit
        save n = case dst of
            Nothing -> return ()
            Just path -> do
                result <- saveCheckpoint session path tag
                unless (require result == fromIntegral n) (error "checkpoint step mismatch")
                report ("saved_step=" ++ show n)
        loop n | n == stop = return ()
        loop n = do
            let (done,offset) = n `divMod` count
                next = min stop ((done+1)*count)
            epoch size d x y session (done+1) offset (next-done*count)
            save next
            loop next
    unless (stop <= target && (stop == target || dst /= Nothing))
        (error "stop step must be within target and early stopping requires --save")
    start <- case src of
        Nothing -> return 0
        Just path -> do
            result <- restoreCheckpoint session path tag
            let n = require result
            unless (n <= fromIntegral stop) (error "checkpoint exceeds target step")
            report ("restored_step=" ++ show n)
            return (fromIntegral n)
    loop start
    if stop < target then return Nothing else fmap Just (parameters session)

run size width compiler root name epochs opts = S.withBuffer (size*784) $ \x -> S.withBuffer (size*10) $ \y -> do
    let (rule,ps,initial) = config width name
        program = trainingProgram size width compiler name
    report ("model=" ++ name ++ " batch=" ++ show size ++ " optimizer=" ++ show rule)
    result <- withData root "train" (60000::Int) $ \d ->
        withSession program initial $ \session -> trainTo size d x y session name epochs opts
    case require result of
        Nothing -> report "paused"
        Just ws -> do
            correct <- evaluate size root name ps ws x y
            rss <- peak
            report ("correct=" ++ show correct ++ "/10000 accuracy_pct=" ++
                show (fromIntegral correct/100 :: Double) ++ " peak_rss_bytes=" ++ show rss)

-- Profiling is a separate invocation. Run the exact first N batches of
-- epoch one so the resulting checkpoint can be compared to normal mode.
trainingProgram size width compiler name =
    let (rule,ps,_) = config width name
    in require (compiler rule ps (inputs size) (\v -> crossEntropy (model name v) (v "y")))

describe size width compiler name = do
    report ("model=" ++ name ++ " batch=" ++ show size)
    mapM_ (\(k,v) -> report ("plan." ++ k ++ "=" ++ show v)) (inspect (trainingProgram size width compiler name))

profile size width compiler root name steps path warmup = do
    unless (steps > warmup) (error "profile requires measured steps after warmup")
    unless (steps > 0 && steps <= batches size) (error "profile steps must fit in one epoch")
    let (_,_,initial) = config width name
        add (k,a) (_,b) = (k,a+b)
        force [] = ()
        force ((_,v):rest) = v `seq` force rest
    result <- withData root "train" (60000::Int) $ \d ->
        S.withBuffer (size*784) $ \x -> S.withBuffer (size*10) $ \y ->
        withSession (trainingProgram size width compiler name) initial $ \session -> do
            order d 12346
            let measure acc i = do
                    start <- now
                    load size d (i*size) x y
                    end <- now
                    r <- profileBuffers now session [("x",x),("y",y)]
                    let sample = ("gather",end-start):snd (require r)
                        totals = if null acc then sample else zipWith add acc sample
                    force totals `seq` return (if i < warmup then [] else totals)
            totals <- foldM measure [] [0..steps-1]
            saved <- saveCheckpoint session path (checkpointTag name)
            unless (require saved == fromIntegral steps) (error "profile step mismatch")
            return totals
    report ("profile.steps=" ++ show (steps-warmup))
    mapM_ (\(k,v) -> report ("profile." ++ k ++ "_ns=" ++ show v)) (require result)

checkpointTag name = "mnist-v1/" ++ name ++ "/shuffle-v1/12345"

main = do
    argv <- getArgs
    case argv of
        "--shape":b:h:rest -> do
            let size = read b :: Int
                width = read h :: Int
            ok <- setShape (fromIntegral size) (fromIntegral width)
            unless (ok == 1) (error "expected batch 50/100/200 and width 128/256/512")
            report ("shape.batch=" ++ show size ++ " shape.hidden=" ++ show width)
            dispatch size width rest
        _ -> dispatch 100 128 argv

dispatch size width argv = do
    let (compiler,args) = case argv of
            "--reference":rest -> (compileReference,rest)
            "--copy-outputs":rest -> (compileCopied,rest)
            "--separate-updates":rest -> (compileSeparate,rest)
            _ -> (compile,argv)
    case args of
        ["--inspect",name] -> describe size width compiler name
        ["--profile",root,name,n,path] -> profile size width compiler root name (read n :: Int) path 0
        ["--profile-warm",root,name,n,path] -> profile size width compiler root name (read n :: Int) path 20
        root:name:n:xs -> case reads n of
            [(epochs,"")] | epochs > 0 && epochs <= maxBound `div` batches size ->
                run size width compiler root name epochs (options (Options Nothing Nothing Nothing) xs)
            _ -> error "invalid epoch count"
        _ -> error "usage: train-mnist [--shape BATCH HIDDEN] [--reference|--copy-outputs|--separate-updates] DIR linear|mlp|mlp-adamw EPOCHS [--resume FILE] [--save FILE] [--stop-step N]"
