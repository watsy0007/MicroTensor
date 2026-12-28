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

size :: Int
size = 100
inputs :: Schema
inputs = [("x",[size,784]),("y",[size,10])]

withData root split count action =
    let path suffix = root ++ "/" ++ split ++ "-" ++ suffix ++ "-ubyte"
    in withCString (path "images-idx3") $ \x -> withCString (path "labels-idx1") $ \y ->
        bracket (openData x y (fromIntegral count)) closeData $ \d -> do
            unless (d /= nullPtr) (error ("missing or invalid MNIST IDX pair: " ++ split))
            action d

load d start x y = S.withPtr x (size*784) $ \a -> S.withPtr y (size*10) $ \b -> do
    ok <- gather d (fromIntegral start) (fromIntegral size) a b
    unless (ok == 1) (error "MNIST batch bounds")

model :: String -> Loss
model "linear" v = linear (v "w") (v "x") + v "b"
model "mlp" v =
    let h = silu (linear (v "w1") (v "x") + v "b1")
    in linear (v "w2") h + v "b2"
model _ _ = error "invalid model"

-- Deterministic Xavier uniform initialization, generated only at startup.
matrix :: Int -> Int -> Int -> [Float]
matrix seed rows cols =
    let bound = sqrt (6 / fromIntegral (rows + cols))
        next x = (48271*x) `mod` 2147483647
    in take (rows*cols) [bound*(2*fromIntegral x/2147483647 - 1) | x <- tail (iterate next seed)]

config :: String -> (Optimizer,Schema,Values)
config "linear" = (SGD 0.25,[("w",[10,784]),("b",[10])],
    [("w",replicate 7840 0),("b",replicate 10 0)])
config "mlp" = (Adam 0.002 0.9 0.999 1e-8,
    [("w1",[128,784]),("b1",[128]),("w2",[10,128]),("b2",[10])],
    [("w1",matrix 23 128 784),("b1",replicate 128 0),
     ("w2",matrix 47 10 128),("b2",replicate 10 0)])
config _ = error "expected linear or mlp"

require (Left e) = error e
require (Right x) = x
report msg = putStrLn msg >> hFlush stdout

epoch d x y session i = do
    t <- now
    order d (fromIntegral (12345+i))
    let train acc offset = do
            load d offset x y
            r <- stepBuffers session [("x",x),("y",y)]
            let total = acc + realToFrac (require r) :: Double
            total `seq` return total
    total <- foldM train 0 [0,size..60000-size]
    end <- now
    let seconds = fromIntegral (end-t)/1e9 :: Double
    report ("epoch=" ++ show i ++ " loss=" ++ show (total/600) ++
        " seconds=" ++ show seconds ++ " images_s=" ++ show (60000/seconds))

-- A separate forward-only plan uses the final snapshot. Test labels never
-- enter the model and no optimizer state is retained during evaluation.
evaluate root name ps ws x y = withData root "t10k" (10000::Int) $ \d -> do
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
                load d offset x y
                scores <- S.runPersistent predict
                labels <- S.readBuffer y (size*10)
                let total = acc + hits scores labels
                total `seq` return total
        foldM test 0 [0,size..10000-size]

run root name epochs = S.withBuffer (size*784) $ \x -> S.withBuffer (size*10) $ \y -> do
    let (rule,ps,initial) = config name
        loss v = crossEntropy (model name v) (v "y")
        program = require (compile rule ps inputs loss)
    report ("model=" ++ name ++ " batch=" ++ show size ++ " optimizer=" ++ show rule)
    result <- withData root "train" (60000::Int) $ \d ->
        withSession program initial $ \session -> do
            mapM_ (epoch d x y session) [1..epochs]
            parameters session
    correct <- evaluate root name ps (require result) x y
    rss <- peak
    report ("correct=" ++ show correct ++ "/10000 accuracy_pct=" ++
        show (fromIntegral correct/100 :: Double) ++ " peak_rss_bytes=" ++ show rss)

main = do
    args <- getArgs
    case args of
        [root,name,n] -> case reads n of
            [(epochs,"")] | epochs > (0::Int) -> run root name epochs
            _ -> error "expected positive epoch count"
        _ -> error "usage: train-mnist DIR linear|mlp EPOCHS"
