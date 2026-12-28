module TestFFNTemplate (testFFNTemplate) where

import Compiler.FFN
import Control.Monad (unless, forM_)
import Data.List (nub)

testFFNTemplate :: IO ()
testFFNTemplate = do
    let check msg ok = unless ok (error ("FFN template: " ++ msg))
        reject p = case p of
            Left _ -> return ()
            Right _ -> error "invalid FFN configuration accepted"
    reject (compile 0 128 192 0.001)
    reject (compile 8 0 192 0.001)
    reject (compile 8 128 192 0)
    reject (compile 8 128 192 (0/0))
    reject (compile (toInteger (maxBound :: Int)) 128 192 0.001)
    forM_ [1,8,32] $ \m -> forM_ [(1,1),(5,3),(128,192),(576,1536),(1024,3072)] $ \(d,f) -> do
        t <- either error return (compile m d f 0.00001)
        let blocks = slots t
            fits i n = maybe False (>= m*n) (lookup i blocks)
        check "capacity" (capacity t == m)
        check "workspace size" (length blocks == 3 && sum (map snd blocks) == m*(d+2*f))
        case steps t of
            [Normalize z,Project Gate z1 g,Project Up z2 u,Activate g1 u1,Project Down g2 o,Residual y] -> do
                check "dependencies" (z == z1 && z == z2 && g == g1 && g == g2 && u == u1 && o == y)
                check "live overlap" (length (nub [z,g,u]) == 3 && g /= o)
                check "capacity mismatch" (fits z d && fits g f && fits u f && fits o d)
            _ -> error "unexpected FFN schedule"
    putStrLn "M11.4 FFN TEMPLATE: 15 layouts + 5 rejections PASS"
