module TestFunctionalAD (run) where

import MicroTensor
import MicroTensor.NN (linear)
import MicroTensor.Autodiff

expect name expected action = do
    result <- action
    if result == Right expected then putStrLn (name ++ " PASS")
        else error (name ++ ": " ++ show result)

reject name action = do
    result <- action
    case result of
        Left _ -> putStrLn (name ++ " PASS")
        Right _ -> error (name ++ ": expected failure")

run :: IO ()
run = do
    let x = vector [1,2,3]
        square v = sumAll (v * v)
        captured v = sumAll (v * x)
        repeated v = let y = v * v in sumAll (y + y)
        loss w = let d = linear w (vector [1,2]) - vector [1,2]
                 in meanAll (d * d)
        weights = matrix [[1,1],[2,2]]
    expect "functional grad" [2,4,6] (eval (grad square x))
    expect "functional pair" (14,[2,4,6]) (valueAndGrad square x)
    expect "equal captured vector" (14,[1,2,3]) (valueAndGrad captured x)
    expect "equal captured scalar" (9,[3]) (valueAndGrad (\t -> t * 3) 3)
    expect "disconnected equal value" (6,[0,0,0]) (valueAndGrad (\_ -> sumAll x) x)
    expect "shared argument" (28,[4,8,12]) (valueAndGrad repeated x)
    expect "gradient composition" [0,0,0] (eval (x - 0.5 * grad square x))
    expect "gradient at expression" [4,8,12] (eval (grad square (x + x)))
    expect "weight loss" (10,[2,4,4,8]) (valueAndGrad loss weights)
    expect "weight gradient shape" [10,20] (eval (grad loss weights |@| vector [1,2]))
    expect "scalar identity" (4,[1]) (valueAndGrad id 4)
    expect "nested capture" [1] (eval (grad (\a -> grad (\b -> a*b) a) 3))
    expect "separate functions" [3,6,9] (eval (grad square x + grad captured x))
    expect "transpose gradient" (21,[1,1,1,1,1,1])
        (valueAndGrad (\a -> sumAll (transpose a)) (matrix [[1,2,3],[4,5,6]]))
    reject "vector loss" (eval (grad id x))
    reject "singleton is not scalar" (valueAndGrad id (vector [1]))
    reject "bad argument" (valueAndGrad (\_ -> 1) (vector []))
    reject "unsupported active maximum" (eval (grad (\t -> sumAll (MicroTensor.maximum 0 t)) x))
