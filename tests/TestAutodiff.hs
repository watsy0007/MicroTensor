module TestAutodiff where
import Tensor
import qualified NodeIndex as I
import CPU (runCPU)
import Autodiff
import Expr (Expr(Ref), lower, (|@|))
import qualified Expr as E
import NN (linearE)
import qualified MicroTensor as M
import qualified TestPublicMath
import qualified TestFunctionalAD
import qualified TestCompile
import qualified Model.FFN as Reference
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
    let left = [1,2,2,3]
        right = [1,2,3,2]
        out = [1,2,2,2]
        a = xs ++ pos
        b = pos ++ xs
        dy = take 8 (seed ++ xs)
    checkVJP "batchMatmul left" left a
        (\x -> input right b >>= batchMatmul x) out dy
    checkVJP "batchMatmul right" right b
        (\x -> input left a >>= (\y -> batchMatmul y x)) out dy
    checkVJP "embedding repeated IDs" [3,2] xs
        (\x -> input [2,2] [2,0,2,2] >>= embedding x) [2,2,2] dy
    reject "batchMatmul different batches" $ do
        x <- input left a
        y <- input [2,1,3,2] b
        batchMatmul x y
    reject "embedding ID gradient" $ do
        x <- input [3,2] xs
        ids <- input [1] [1]
        y <- embedding x ids
        d <- fill [1,2] 1
        fmap head (vjp y d [ids])
    point "shared square" (\x -> mul x x)
    point "repeated divisor" (\x -> divide x x)

main :: IO ()
main = do
    let keys = [0,2,5,9,15,20]
        original = I.index [(i,i) | i <- keys]
        updated = I.replace 0 7 (I.replace 9 8 (I.replace 20 6 original))
    if map (flip I.findIndex original) keys == map Just keys &&
       map (flip I.findIndex updated) keys == map Just [7,2,5,8,15,6] &&
       I.findIndex 3 updated == Nothing && I.findIndex 21 updated == Nothing
        then putStrLn "persistent sparse node index PASS"
        else error "incorrect node index"
    TestPublicMath.run
    TestFunctionalAD.run
    TestCompile.run
    ffnTests
    expect "meanAll gradient" [2,2] [0.25,0.25,0.25,0.25] $ do
        t <- input [2,2] [1..4]
        loss <- lower (M.meanAll (M.transpose (Ref t)))
        grad loss t
    literalTests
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
    matmulTests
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
    expect "targets after loss" [] [4] $ do
        x <- scalar 2
        loss <- mul x x
        later <- add loss x
        ds <- gradients loss [later,x,later]
        case ds of
            [a,b,c] -> add a b >>= add c
            _ -> failGraph "wrong gradient count"
    expect "empty target list" [] [5] $ do
        x <- scalar 5
        ds <- gradients x []
        check (null ds) "unexpected adjoints"
        return x
    expect "inactive maximum" [] [3] $ do
        x <- scalar 2
        m <- input [2] [1,3] >>= maxAlong 0 >>= reshape []
        mul x m >>= (\y -> grad y x)
    finite

literalTests :: IO ()
literalTests = do
    let x = M.vector [1,2,3]
        y = M.vector [4,5,6]
        z = x * y + 2
        a = M.matrix [[1,2,3],[4,5,6]]
    expect "literal vector" [3] [6,12,20] (lower z)
    expect "literal scalar" [] [3] (lower (M.sumAll (M.scalar 3)))
    expect "literal matrix" [2,1] [14,32] (lower (a |@| M.matrix [[1],[2],[3]]))
    expect "literal tensor" [1,2,2] [2,3,4,5] (lower (M.tensor [1,2,2] [1..4] + 1))
    expect "total transpose" [] [21] (lower (M.sumAll (E.transposeE a)))
    expect "total expanded" [] [12] (lower (M.sumAll (E.expandE [2,3] x)))
    expect "total gradient" [3] [4,5,6] $ do
        t <- input [3] [1,2,3]
        loss <- lower (M.sumAll (Ref t * y + 2))
        grad loss t
    expect "literal sharing" [3] [2,4,6] $ do
        out <- lower (x + M.vector [1,2,3])
        tape <- graphTape [out]
        check (length [() | (_,Input _) <- tape] == 1) "literal not shared"
        return out
    expect "repeated binary edges" [] [16] $ do
        t <- scalar 2
        let z = Ref t * Ref t
        out <- lower (z + z)
        tape <- graphTape [out]
        case tape of
            [(_,Binary Add a b),(u,Binary Mul c d),_] ->
                check (a == b && a == nodeId u && c == d && c == nodeId t) "lost edge"
            _ -> failGraph "unexpected repeated graph"
        grad out t >>= add out
    expect "distinct equal inputs" [] [1] $ do
        u <- scalar 2
        v <- scalar 2
        out <- lower (Ref u - Ref v)
        grad out u
    expect "repeated operand mismatch" [] [9] $
        lower ((M.scalar 2 + 2) + (M.scalar 2 + 3))
    expect "deep repeated gradient" [] [65536] $ do
        t <- scalar 1
        let double z = z + z
        y <- lower (iterate double (Ref t) !! 16)
        grad y t
    expect "literal signed zero" [1] [0] $ do
        out <- lower (M.vector [0] + M.vector [negate 0])
        tape <- graphTape [out]
        check (length [() | (_,Input _) <- tape] == 2) "merged signed zero"
        return out
    reject "empty vector" (lower (M.vector []))
    reject "empty matrix" (lower (M.matrix []))
    reject "empty row" (lower (M.matrix [[]]))
    reject "ragged matrix" (lower (M.matrix [[1,2],[3],[4,5,6]]))
    reject "tensor invalid size" (lower (M.tensor [2,2] [1..3]))
    reject "tensor zero axis" (lower (M.tensor [2,0] []))
    reject "literal prefix mismatch" (lower (x + M.tensor [3] [1,2]))
    result <- M.eval (M.sumAll z)
    case result of
        Right [38] -> putStrLn "literal eval PASS"
        _ -> error (show result)

matmulTests :: IO ()
matmulTests = do
    let v = M.vector [1,2,3]
        a = M.matrix [[1,2,3],[4,5,6]]
        b = M.transpose a
        x = M.tensor [2,2,3] [1..12]
    expect "dot scalar" [] [32] (lower (v |@| M.vector [4,5,6]))
    expect "matrix vector" [2] [14,32] (lower (M.matmul a v))
    expect "vector matrix" [2] [14,32] (lower (v |@| b))
    expect "matrix matrix direct" [2,2] [14,32,32,77] $ do
        out <- lower (a |@| b)
        tape <- graphTape [out]
        check (null [() | (_,Reshape _) <- tape]) "redundant matrix reshape"
        return out
    expect "batch shared matrix" [2,2,2] [14,32,32,77,50,122,68,167] $ do
        out <- lower (x |@| b)
        tape <- graphTape [out]
        check (length [() | (_,MatMul _ _) <- tape] == 1) "expected one matmul"
        return out
    expect "batch vector" [2,2] [14,32,50,68] (lower (x |@| v))
    expect "batch permuted" [2,2] [14,50,32,68] (lower (M.permute [1,0,2] x |@| v))
    expect "singleton columns" [1,2,1,1] [14,32]
        (lower (M.reshape [1,2,1,3] a |@| M.reshape [3,1] v))
    expect "singleton vector result" [1] [14] (lower (v |@| M.reshape [3,1] v))
    expect "shared dot gradient" [3] [2,4,6] $ do
        t <- input [3] [1..3]
        loss <- lower (Ref t |@| Ref t)
        grad loss t
    reject "matmul left scalar" (lower (1 |@| v))
    reject "matmul right scalar" (lower (v |@| 1))
    reject "matmul unequal vectors" (lower (v |@| M.vector [1,2]))
    reject "matmul unequal inner" (lower (x |@| a))
    reject "matmul batched rhs" (lower (v |@| M.tensor [1,3,2] [1..6]))
    reject "graph primitive stays rank 2" $ do
        t <- fill [3] 1
        matmul t t
    let values = [0.2,-0.5,0.7]
        weights = [0.5,-1,0.75,0.25,0.1,0.3]
        batch = M.tensor [2,2,3] (values ++ values ++ weights)
        seed = [0.5,0.25,-0.3,0.7,0.1,-0.6,0.8,0.4]
    checkVJP "dot lhs" [3] values
        (\t -> lower (Ref t |@| M.vector values)) [] [0.5]
    checkVJP "vector matrix lhs" [3] values
        (\t -> lower (Ref t |@| M.tensor [3,2] weights)) [2] (take 2 seed)
    checkVJP "batch vector rhs" [3] values
        (\t -> lower (batch |@| Ref t)) [2,2] (take 4 seed)
    checkVJP "batch matrix lhs" [2,2,3] (values ++ values ++ weights)
        (\t -> lower (Ref t |@| M.tensor [3,2] weights)) [2,2,2] seed
    checkVJP "shared matrix rhs" [3,2] weights
        (\t -> lower (batch |@| Ref t)) [2,2,2] seed

-- Non-square weights and distinct gate/up values catch layout and order errors.
ffnTests :: IO ()
ffnTests = do
    let ns = [1,0.75]
        gs = [0.5,-0.25,0.2,0.1,-0.3,0.4]
        us = [0.1,0.3,-0.4,0.2,0.5,0.6]
        ds = [0.3,0.2,-0.1,0.2,-0.5,0.4]
        xs = [0.4,-0.7,0.5,0.2]
        seed = [0.5,-0.25,0.3,0.6]
        norm = M.vector ns
        gate = M.tensor [3,2] gs
        up = M.tensor [3,2] us
        down = M.tensor [2,3] ds
        block = TestPublicMath.ffn norm gate up down
        reference = do
            n <- input [2] ns
            g <- input [3,2] gs
            u <- input [3,2] us
            d <- input [2,3] ds
            x <- input [2,2] xs
            Reference.ffn 1e-6 n g u d x
    expected <- evaluate reference
    expect "public FFN reference" [2,2] expected $ do
        out <- lower (block (M.tensor [2,2] xs))
        tape <- graphTape [out]
        check (length [() | (_,MatMul _ _) <- tape] == 3) "FFN projection count"
        check (length [() | (_,Unary Sqrt _) <- tape] == 1) "FFN normalization duplicated"
        return out
    expect "public FFN vector" [2] (take 2 expected)
        (lower (block (M.vector (take 2 xs))))
    expect "public FFN rank3" [1,2,2] expected
        (lower (block (M.tensor [1,2,2] xs)))
    checkVJP "public FFN input" [2,2] xs
        (\x -> lower (block (Ref x))) [2,2] seed
    checkVJP "public FFN gate" [3,2] gs
        (\g -> lower (TestPublicMath.ffn norm (Ref g) up down (M.tensor [2,2] xs)))
        [2,2] seed
