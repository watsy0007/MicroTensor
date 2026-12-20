module TestProjection (testProjection) where
import Model.Projection
import Model.FFNProjection
import Data.IORef
import Control.Monad (unless)

testProjection :: IO ()
testProjection = do
    testScheduling
    logRef <- newIORef ([] :: [String])
    let record s = modifyIORef logRef (\xs -> xs ++ [s])
        prepare n b = record ("prepare:" ++ show n ++ ":" ++ b)
        project name w x y = record (name ++ ":" ++ w ++ ":" ++ x ++ ":" ++ y)
        plan = either error id (ffnProjection 32 64 "gate" "up" "down" "z" "g" "u" "y")
        expected = ["prepare:32:z", "ffn_gate:gate:z:g", "ffn_up:up:z:u", "prepare:64:g", "ffn_down:down:g:y"]
        reject result = case result of
            Left _ -> return ()
            Right _ -> error "invalid projection accepted"
    reject (projectionGroup 0 "z" [Projection "gate" 64 "w" "g"])
    reject (projectionGroup 32 "z" ([] :: [Projection String String]))
    reject (projectionGroup 32 "z" [Projection "gate" 0 "w" "g"])
    reject (projectionGroup 32 "z" [Projection "" 64 "w" "g"])
    runGateUp prepare project plan
    runDown prepare project plan
    runGateUp prepare project plan
    runDown prepare project plan
    actual <- readIORef logRef
    unless (actual == expected ++ expected) (error "projection preparation/order mismatch")
    putStrLn "M712 PROJECTION CONTRACT: PASS"

-- The same physical input may represent different logical versions.
-- Width changes and compute barriers must also prevent grouping.
testScheduling :: IO ()
testScheduling = do
    let p i n name = Project i n "z" (Projection name 64 name name) name
        sizes steps = fmap (map size) (scheduleProjections steps)
        size (Left _) = 0
        size (Right (_,traces)) = length traces
        check steps expected = unless (sizes steps == Right expected)
            (error "projection scheduling mismatch")
    check [p 1 32 "g",p 1 32 "u"] [2]
    check [p 1 32 "g",p 2 32 "u"] [1,1]
    check [p 1 32 "g",p 1 64 "u"] [1,1]
    check [p 1 32 "g",Compute "barrier",p 1 32 "u"] [1,0,1]
    check [Project 1 32 "z" (Projection "q" 64 "q" "q") "q",
           Project 1 32 "z" (Projection "k" 16 "k" "k") "k",
           Project 1 32 "z" (Projection "v" 16 "v" "v") "v"] [3]
    check [] []
    case scheduleProjections [p 1 0 "g"] of
        Left _ -> return ()
        Right _ -> error "invalid scheduled projection accepted"
    putStrLn "M733 PROJECTION SCHEDULING: 7/7 PASS"
