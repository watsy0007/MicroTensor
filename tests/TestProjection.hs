module TestProjection (testProjection) where
import Model.Projection
import Model.FFNProjection
import Data.IORef
import Control.Monad (unless)

testProjection :: IO ()
testProjection = do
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
