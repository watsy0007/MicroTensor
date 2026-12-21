module TestReferenceAttention where
import Tensor
import Attention
import TestNN (expect, reject)

main :: IO ()
main = do
    expect "rope adjacent pairs" [1,1,4] [cos 1,sin 1,2*cos 0.01,2*sin 0.01] $ input [1,1,4] [1,0,2,0] >>= rope 10000 1
    expect "rope positions and heads" [2,2,2] [1,2,3,4,cos 1-2*sin 1,sin 1+2*cos 1,3*cos 1-4*sin 1,3*sin 1+4*cos 1] $ input [2,2,2] [1,2,3,4,1,2,3,4] >>= rope 10000 0
    expect "causal MHA" [2,2,1] [2,10,4,20] $ do
        q <- fill [2,2,1] 0; k <- fill [2,2,1] 0; v <- input [2,2,1] [2,10,6,30]; attention 0 q k v
    expect "GQA head mapping" [2,4,1] [2,2,10,10,4,4,20,20] $ do
        q <- fill [2,4,1] 0; k <- fill [2,2,1] 0; v <- input [2,2,1] [2,10,6,30]; attention 0 q k v
    expect "MQA scaled scores offset" [1,2,2] [3.2177187300278276,0,2,0] $ do
        q <- input [1,2,2] [1,1,0,0]; k <- input [2,1,2] [0,0,1,1]; v <- input [2,1,2] [0,0,4,0]; attention 1 q k v
    expect "self attention projections" [2,2] [1,2,2,3] $ do
        x <- input [2,2] [1,2,3,4]; z <- fill [2,2] 0; w <- input [2,2] [1,0,0,1]; selfAttention 10000 1 1 z z w w x
    reject "rope odd dim" $ fill [1,1,3] 0 >>= rope 10000 0
    reject "rope negative position" $ fill [1,1,2] 0 >>= rope 10000 (-1)
    reject "rope invalid base" $ fill [1,1,2] 0 >>= rope 0 0
    reject "attention invalid groups" $ do q <- fill [1,3,2] 0; k <- fill [1,2,2] 0; attention 0 q k k
    reject "attention invalid offset" $ do q <- fill [1,1,2] 0; attention 1 q q q
    reject "attention mismatched values" $ do q <- fill [1,1,2] 0; v <- fill [1,1,3] 0; attention 0 q q v
    putStrLn "M2.2 tests passed"
