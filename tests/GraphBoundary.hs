module GraphBoundary (testGraphBoundary) where
import Tensor
import qualified Expr as E

reject :: String -> Either String a -> IO ()
reject label result = case result of
    Left "tensor belongs to a completed graph" -> return ()
    Left e -> error (label ++ ": unexpected failure " ++ e)
    Right _ -> error (label ++ ": accepted completed tensor")

testGraphBoundary :: IO ()
testGraphBoundary = do
    testIndex
    (a,ns) <- either error return (runGraph (scalar 2))
    either error return (validateGraph a ns)
    reject "left operand" (runGraph (scalar 3 >>= add a))
    reject "right operand" (runGraph (do b <- scalar 3; add b a))
    reject "direct return" (runGraph (scalar 3 >> return a))
    reject "multi-output" (runStorageGraphMany (do b <- scalar 3; return [b,a]))
    reject "expression sharing" (runGraph (do b <- scalar 3; E.lower (E.Ref b + E.Ref a)))
    reject "unary" (runGraph (scalar 3 >> neg a))
    reject "view" (runGraph (scalar 3 >> reshape [1] a))
    let (os,_) = cseGraph [a] ns
    reject "CSE output" (runGraph (scalar 3 >>= add (head os)))
    (w,_) <- either error return (runStorageGraph (external [2,2] 0))
    reject "matmul" (runStorageGraph (external [2,2] 1 >>= matmul w))
    case runStorageGraphMany (do x <- scalar 2; y <- add x x; return [y,x,y]) of
        Right (ts,nodes) | map nodeId ts == [1,0,1] && length nodes == 2 -> return ()
        _ -> error "local sharing or output order changed"
    case runStorageGraphMany (do
        q <- fill [1,2,2] 0
        k <- fill [3,1,2] 0
        n <- scalar 1
        s <- prefixScores q k n
        return [q,s]) of
        Left "prefix intermediate escaped" -> return ()
        _ -> error "prefix escaped through secondary output"
    putStrLn "GRAPH BOUNDARY: PASS"

testIndex :: IO ()
testIndex = do
    (out,_) <- either error return (runGraph (scalar 1))
    let bad ref = case validateGraph out [Node 0 [] (Unary Neg ref),Node 1 [] (Fill 0)] of
            Left "invalid graph reference" -> return ()
            _ -> error "non-topological reference accepted"
    mapM_ bad [-1,0,1,2]
    let escaped g = case runStorageGraph g of
            Left "prefix intermediate escaped" -> return ()
            _ -> error "invalid prefix consumer accepted"
    escaped $ do
        q <- fill [1,2,2] 0
        k <- fill [3,1,2] 0
        n <- scalar 1
        other <- scalar 1
        s <- prefixScores q k n
        p <- prefixSoftmax s other
        prefixValues p k other
    escaped $ do
        x <- fill [2,3] 1
        n <- scalar 2
        p <- prefixSoftmax x n
        neg p
    (outs,ns) <- either error return (runStorageGraphMany $ do
        a <- input [] [1]
        b <- input [] [1]
        c <- scalar 0
        d <- scalar 0
        u <- neg a
        v <- neg a
        w <- unary Exp a
        x <- sub u w
        y <- sub v w
        z <- sub w u
        return [a,b,c,d,u,v,w,x,y,z,u])
    let (os,cs) = cseGraph outs ns
    if map nodeId os == [0,1,2,3,4,4,5,6,6,7,4] && length cs == 8
        then mapM_ (\t -> either error return (validateGraph t cs)) os
        else error "CSE identity, collision or operand order"
    putStrLn "INDEXED VALIDATION AND CSE: PASS"
