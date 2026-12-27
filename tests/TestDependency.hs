module TestDependency (testDependency) where

import Runtime.Dependency
import Control.Monad (unless)

-- A diamond, a dead branch, and a repeated operand.
testDependency :: IO ()
testDependency = do
    let nodes = [(0,[]),(1,[0]),(2,[1]),(3,[1]),(4,[2,3]),(5,[0]),(6,[4,4])]
        live outputs = map fst (reachable fst snd outputs nodes)
        verify name ok = unless ok (error ("dependency: " ++ name))
    verify "diamond" (live [4] == [0,1,2,3,4])
    verify "multiple outputs" (live [2,3] == [0,1,2,3])
    verify "repeated outputs" (live [4,4] == [0,1,2,3,4])
    verify "repeated operands" (live [6] == [0,1,2,3,4,6])
    verify "edge counts" (useCounts [6,6] nodes == [(0,2),(1,2),(2,1),(3,1),(4,2),(6,2)])
    let sparse = [(90,[7]),(20,[7]),(3,[90,90]),(1000,[3,7])]
        keep roots = map fst (reachable fst snd roots sparse)
    verify "unordered IDs and external edges" (keep [7,1000,1000] == [90,3,1000])
    verify "external output only" (null (keep [7]))
    verify "no outputs" (null (keep []))
    putStrLn "M721 DEPENDENCY: 8/8 PASS"
