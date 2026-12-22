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
