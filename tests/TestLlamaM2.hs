module TestLlamaM2 where
import Tensor
import Llama
import TestNNM2 (expect, reject)

cfg :: Config
cfg = Config 2 2 2 1 1 3 4 0.00001 10000

fixture :: Graph ModelWeights
fixture = do
    e <- input [3,2] [1,2,3,4,-1,2]
    n <- fill [2] 1
    z <- fill [2,2] 0
    i <- input [2,2] [1,0,0,1]
    let a = LayerWeights n z z i i n i i i
        b = LayerWeights n i i i i n i i i
    return (ModelWeights e [a,b] n e)

main :: IO ()
main = do
    expect "full forward two layers" [2,3] [3.1427121977043164, 6.773478201807396, 2.166604584906792, 3.147324821859857, 7.046976790185383, 1.642670528928518] $ fixture >>= \w -> forward cfg w [0,1]
    expect "causal prefix" [1,3] [3.1427121977043164, 6.773478201807396, 2.166604584906792] $ fixture >>= \w -> forward cfg w [0]
    expect "normalized hidden states" [2,2] [0.48805380639876234, 1.327329195652777, 0.7523271464656693, 1.1974988376970936] $ fixture >>= \w -> hiddenStates cfg w [0,1]
    expect "zero branches residual" [1,2] [3,4] $ do
        n <- fill [2] 1; z <- fill [2,2] 0; x <- input [1,2] [3,4]
        block cfg (LayerWeights n z z z z n z z z) x
    reject "invalid layer count" $ do w <- fixture; forward (cfg {layerCount = 1}) w [0]
    reject "invalid heads" $ do w <- fixture; forward (cfg {queryHeads = 2}) w [0]
    reject "zero heads" $ do w <- fixture; forward (cfg {kvHeads = 0}) w [0]
    reject "invalid epsilon" $ do w <- fixture; forward (cfg {normEps = 0}) w [0]
    reject "context overflow" $ fixture >>= \w -> forward cfg w [0,0,0,0,0]
    reject "empty tokens" $ fixture >>= \w -> forward cfg w []
    reject "invalid token" $ fixture >>= \w -> forward cfg w [3]
    reject "invalid output weights" $ do w <- fixture; z <- fill [2,2] 0; forward cfg (w {outputWeight = z}) [0]
    reject "invalid norm shape" $ do w <- fixture; z <- fill [1] 1; forward cfg (w {finalNorm = z}) [0]
    reject "invalid layer weights" $ do
        w <- fixture; z <- fill [1,2] 0
        case layers w of
            a:bs -> forward cfg (w {layers = (a {wk = z}):bs}) [0]
            _ -> failGraph "fixture"
    putStrLn "M2.3 tests passed"
