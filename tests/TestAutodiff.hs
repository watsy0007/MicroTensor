module TestAutodiff where
import Tensor
import CPU (runCPU)
import Autodiff
import Expr (Expr(Ref), lower, (|@|))
import qualified Expr as E
import NN (linearE)
import GradientCheck (checkVJP)

evaluate :: Graph Tensor -> IO [Float]
evaluate g = do
    r <- runCPU g
    case r of
        Left e -> error e
        Right xs -> return xs

expect name s values g = do
    actual <- evaluate (do t <- g; check (shape t == s) name; return t)
    if actual == values then putStrLn (name ++ " PASS")
        else error (name ++ show actual)

reject name g = case runGraph g of
    Left _ -> putStrLn (name ++ " PASS")
    Right _ -> error name

objective x = do
    w <- input [3,2] [1,2,0.5,-1,0.75,0.25]
    z <- matmul x w
    e <- expT z
    b <- scalar 2
    p <- add e b >>= sqrtT >>= logT
    q <- divide p b
    r <- sub q p >>= neg
    mul r r >>= meanAlong 1 >>= sumAlong 0 >>= reshape []

finite :: IO ()
finite = do
    let xs = [0.2,-0.7,0.4,0.8,0.3,-0.1]
        pos = [0.5,1.2,1.6,0.9,1.1,1.5]
        seed = [-0.3,0.8,0.7,0.2,-0.6,0.4]
        point name f = checkVJP name [2,3] pos f [2,3] seed
        rhs op x = input [2,3] xs >>= (\a -> binary op a x)
        lhs op x = input [2,3] pos >>= binary op x
    checkVJP "composite" [2,3] xs objective [] [1]
    mapM_ (\op -> point (show op) (unary op)) [Neg,Exp,Log,Sqrt]
    mapM_ (\op -> do
        checkVJP (show op ++ " lhs") [2,1] [-0.6,0.4] (lhs op) [2,3] seed
        checkVJP (show op ++ " rhs") [3] [1.2,0.7,1.5] (rhs op) [2,3] seed)
        [Add,Sub,Mul,Div]
    checkVJP "scalar broadcast" [] [0.4] (lhs Mul) [2,3] seed
    checkVJP "expand" [1,3,1] [0.2,0.3,-0.4] (expand [2,3,2]) [2,3,2] (seed ++ xs)
    checkVJP "permute reshape" [2,3,2] (xs ++ pos)
        (\x -> permute [1,2,0] x >>= reshape [4,3]) [4,3] (seed ++ xs)
    checkVJP "sum" [2,3] xs (sumAlong 0) [1,3] [0.1,0.6,-0.2]
    checkVJP "mean" [2,3] xs (meanAlong (-1)) [2,1] [0.5,-0.9]
    checkVJP "matmul left" [2,3] xs
        (\x -> input [3,2] pos >>= matmul x) [2,2] (take 4 seed)
    checkVJP "matmul right" [3,2] pos
        (\x -> input [2,3] xs >>= (\a -> matmul a x)) [2,2] (take 4 seed)
    point "shared square" (\x -> mul x x)
    point "repeated divisor" (\x -> divide x x)

main :: IO ()
main = do
    expect "expr matrix transpose" [2,2] [14,32,32,77] $ do
        x <- input [2,3] [1..6]
        lower (Ref x |@| E.transposeE (Ref x))
    expect "expr linear vector" [2] [14,32] $ do
        x <- input [3] [1..3]
        w <- input [2,3] [1..6]
        lower (linearE (Ref w) (Ref x))
    expect "expr linear rank3" [2,1,2] [14,32,32,77] $ do
        x <- input [2,1,3] [1..6]
        w <- input [2,3] [1..6]
        lower (linearE (Ref w) (Ref x))
    expect "expr view sharing keys" [2,2] [2,5,5,8] $ do
        x <- input [4] [1..4]
        let a = E.reshapeE [2,2] (Ref x)
        lower (E.permuteE [0,1] a + E.transposeE a)
    expect "expr shared matmul gradient" [2,2] [8,8,12,12] $ do
        x <- input [2,2] [1..4]
        w <- input [2,2] [1..4]
        let h = Ref x |@| Ref w
        loss <- lower (E.reshapeE [] (E.sum 0 (E.sum 1 (h + h))))
        tape <- graphTape [loss]
        check (length [() | (_,MatMul _ _) <- tape] == 1) "duplicate matmul"
        grad loss w
    reject "expr rank-1 matmul" $ do
        x <- fill [2] 1
        lower (Ref x |@| Ref x)
    reject "expr incompatible linear" $ do
        w <- fill [2,3] 1
        lower (linearE (Ref w) (Ref w |@| E.transposeE (Ref w)))
    reject "expr invalid reshape" $ do
        x <- fill [2] 1
        lower (E.reshapeE [3] (Ref x))
    reject "expr invalid transpose" $ do
        x <- fill [2] 1
        lower (E.transposeE (Ref x))
    checkVJP "expr broadcast linear" [3] [0.2,-0.5,0.7]
        (\x -> do
            w <- input [2,3] [1..6]
            lower (linearE (Ref w) (E.expandE [2,3] (Ref x))))
        [2,2] [0.1,-0.2,0.5,0.3]
    expect "shared" [] [12] $ do
        x <- scalar 3
        y <- mul x x
        z <- add y y
        grad z x
    expect "broadcast" [1,2] [4,6] $ do
        x <- input [1,2] [2,3]
        a <- input [2,1,2] [1,2,3,4]
        y <- mul x a
        d <- fill [2,1,2] 1
        fmap head (vjp y d [x])
    expect "divisor" [] [-3] $ do
        x <- scalar 2
        a <- input [2] [4,8]
        divide a x >>= sumAlong 0 >>= reshape [] >>= (\y -> grad y x)
    expect "views" [2] [6,15] $ do
        x <- input [2] [1,2]
        y <- expand [1,3,2] x >>= permute [2,0,1]
        d <- input [2,1,3] [1..6]
        fmap head (vjp y d [x])
    expect "matmul rhs" [2,1] [7,10] $ do
        x <- input [2,2] [1..4]
        w <- fill [2,1] 1
        y <- matmul x w
        d <- input [2,1] [1,2]
        fmap head (vjp y d [w])
    expect "disconnected" [2] [0,0] $ do
        x <- fill [2] 1
        y <- scalar 1
        grad y x
    reject "non-scalar" $ do x <- fill [1] 1; grad x x
    reject "bad seed" $ do x <- fill [1] 1; d <- scalar 1; fmap head (vjp x d [x])
    reject "maximum" $ do
        x <- fill [2] 1
        y <- maxAlong 0 x >>= reshape []
        grad y x
    expect "multiple targets" [] [27] $ do
        x <- scalar 2
        y <- mul x x
        z <- mul y x
        ds <- gradients z [x,y,x,z]
        case ds of
            [a,b,c,d] -> do
                check (a == c) "repeated target"
                t <- add a b >>= add c
                add t d
            _ -> failGraph "wrong gradient count"
    expect "inactive maximum" [] [3] $ do
        x <- scalar 2
        m <- input [2] [1,3] >>= maxAlong 0 >>= reshape []
        mul x m >>= (\y -> grad y x)
    finite
