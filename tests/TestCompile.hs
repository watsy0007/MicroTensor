module TestCompile (run) where
import MicroTensor
import qualified CompileContract as Contract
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

prepare compile dims f = case compile dims f of
    Left e -> error e
    Right program -> return program

run :: IO ()
run = do
    let loss x = sumAll (x*x)
        twice x = share x (\y -> y + y)
        x = vector [1,2,3]
        shared = twice (grad loss x)
    -- A captured argument and the innermost binder can have equal values.
    let nested a = share 2 (\b -> share 4 (\_ -> a) - share 4 (\_ -> b))
        mixed a = grad (\b -> a*b) a - grad (\b -> b*b) a
        repeated t = let d = grad loss t in d+d
    expect "distinct lexical captures" [1] (eval (grad nested 2))
    expect "different nested gradients" [-1] (eval (grad mixed 3))
    expect "share vs gradient" [3] (eval (share 3 (\a -> a*a) - grad (\b -> b*b) 3))
    expect "automatic gradient sharing" [4,8,12] (eval (repeated x))
    case runGraph (lower (repeated x)) of
        Right (_,ns) | length [() | Node _ _ (Input _) <- ns] == 1 ->
            putStrLn "automatic single gradient input PASS"
        _ -> error "automatic gradient lowered twice"
    let signed z = share 1 (\a -> a / scalar z)
    expect "signed zero in binding body" [1/0] (eval (signed 0 - signed (negate 0)))
    let undefinedRatio = let z = scalar 0 in z/z
    result <- eval undefinedRatio
    case result of
        Right [v] | v /= v -> putStrLn "repeated zero division PASS"
        _ -> error "folded zero division"
    expect "binding level isolation" [1] (eval
        (share 3 (\a -> grad (\b -> (a+a) + (b-a)) a)))
    expect "shared gradient" [4,8,12] (eval shared)
    case runGraph (lower shared) of
        Right (_,ns) | length [() | Node _ _ (Input _) <- ns] == 1 ->
            putStrLn "single gradient input PASS"
        _ -> error "gradient lowered twice"
    expect "through share" [4,8,12] (eval (grad (\t -> sumAll (twice (t*t))) x))
    expect "nested share" [3,6,9] (eval (share x (\a -> share (a+a) (\b -> a+b))))
    eval (share (vector []) (\_ -> 1)) >>= reject "strict share"
    Contract.shapes "reference" C.compile C.inputShape C.outputShape
    Contract.shapes "arena" C.compileArena C.inputShape C.outputShape
    compiled C.compile
    compiled C.compileArena
    p <- prepare C.compile [4] id
    q <- prepare C.compileArena [4] (negate . negate . negate)
    case (C.arenaElements p,C.arenaElements q) of
        (Nothing,Just 8) -> putStrLn "arena reuses dead storage PASS"
        _ -> error "unexpected CPU arena capacity"
    expect "arena chain" [-1,-2,-3,-4] (C.run q [1..4])

compiled compile = do
    let loss x = sumAll (x*x)
        twice x = share x (\y -> y + y)
        build = prepare compile
    p <- build [3] (twice . grad loss)
    expect "compiled gradient" [4,8,12] (C.run p [1,2,3])
    expect "rebind gradient" [-4,0,16] (C.run p [-1,0,4])
    C.run p [1,2] >>= reject "short input"
    C.run p [1,2,3,4] >>= reject "long input"
    Contract.oversized (C.run p)
    expect "reuse after error" [4,8,12] (C.run p [1,2,3])
    q <- build [] (\t -> t + 0)
    expect "slot distinct from zero" [7] (C.run q [7])
    r <- build [2] id
    expect "slot as output" [3,2] (C.run r [3,2])
    s <- build [2,3] transpose
    expect "compiled view" [1,4,2,5,3,6] (C.run s [1..6])
    c <- build [2] (\_ -> 5)
    expect "constant output" [5] (C.run c [1,2])
    reject "bad compile shape" (compile [0] id)
    reject "bad compile body" (compile [2] transpose)
    v <- build [2,2] (\t -> share (transpose t) (\a -> a + negate (negate t)))
    expect "late transpose consumer" [2,5,5,8] (C.run v [1..4])
    w <- build [2,2] (reshape [4] . transpose)
    expect "reshape copies strided view" [1,3,2,4] (C.run w [1..4])
    b <- build [2] (expand [2,2])
    expect "broadcast output" [1,2,1,2] (C.run b [1,2])
    d <- build [] (grad (grad (\a -> a*a)))
    expect "compiled second derivative" [2] (C.run d [3])
