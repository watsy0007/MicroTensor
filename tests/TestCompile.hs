module TestCompile (run) where
import MicroTensor
import MicroTensor.Autodiff (grad)
import qualified MicroTensor.Compile as C
import Expr (lower)
import Tensor (runGraph, Node(..), Op(..))

expect name expected action = do
    result <- action
    if result == Right expected then putStrLn (name ++ " PASS")
        else error (name ++ " " ++ show result)

reject name (Left _) = putStrLn (name ++ " PASS")
reject name _ = error (name ++ " expected failure")

prepare dims f = case C.compile dims f of
    Left e -> error e
    Right program -> return program

run :: IO ()
run = do
    let loss x = sumAll (x*x)
        twice x = share x (\y -> y + y)
        x = vector [1,2,3]
        shared = twice (grad loss x)
    expect "shared gradient" [4,8,12] (eval shared)
    case runGraph (lower shared) of
        Right (_,ns) | length [() | Node _ _ (Input _) <- ns] == 1 ->
            putStrLn "single gradient input PASS"
        _ -> error "gradient lowered twice"
    expect "through share" [4,8,12] (eval (grad (\t -> sumAll (twice (t*t))) x))
    expect "nested share" [3,6,9] (eval (share x (\a -> share (a+a) (\b -> a+b))))
    eval (share (vector []) (\_ -> 1)) >>= reject "strict share"
    p <- prepare [3] (twice . grad loss)
    expect "compiled gradient" [4,8,12] (C.run p [1,2,3])
    expect "rebind gradient" [-4,0,16] (C.run p [-1,0,4])
    C.run p [1,2] >>= reject "short input"
    C.run p [1,2,3,4] >>= reject "long input"
    expect "reuse after error" [4,8,12] (C.run p [1,2,3])
    q <- prepare [] (\t -> t + 0)
    expect "slot distinct from zero" [7] (C.run q [7])
    r <- prepare [2] id
    expect "slot as output" [3,2] (C.run r [3,2])
    s <- prepare [2,3] transpose
    expect "compiled view" [1,4,2,5,3,6] (C.run s [1..6])
    c <- prepare [2] (\_ -> 5)
    expect "constant output" [5] (C.run c [1,2])
    reject "bad compile shape" (C.compile [0] id)
    reject "bad compile body" (C.compile [2] transpose)
