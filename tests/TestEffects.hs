module TestEffects (testEffects) where

import Runtime.ModelPlan
import Runtime.PlanBuilder
import Control.Monad (unless)
import Data.IORef

testEffects :: IO ()
testEffects = do
    let verify name ok = unless ok (error ("effects: " ++ name))
        tasks = [Task 1 [0] "input", Task 2 [0] "dead",
                 EffectTask 3 [1] "write", Task 4 [3] "value",
                 EffectTask 5 [3] "read"]
        rejects result = case result of Left _ -> True; Right _ -> False
    verify "effect-only roots" (compileTasks [0] [] tasks == Right ["input","write","read"])
    verify "value and effect roots" (compileTasks [0] [4] tasks == Right ["input","write","value","read"])
    verify "shared effect once" (compileTasks [0] [3,3] tasks == Right ["input","write","read"])
    verify "unknown dependency" (rejects (compileTasks [0] [] [EffectTask 1 [9] ()]))
    verify "duplicate producer" (rejects (compileTasks [0] [] [Task 1 [0] (),EffectTask 1 [0] ()]))
    verify "forward effect dependency" (rejects (compileTasks [0] [] [EffectTask 1 [2] (),Task 2 [0] ()]))
    ref <- newIORef ([] :: [Integer])
    let record n = modifyIORef ref (++ [n])
        Build build = do
            a <- emit [0] (record 1)
            _ <- emitEffect [a] (record 2)
            _ <- emit [0] (record 99)
            emitEffect [0] (record 3)
    (_,_,rev) <- either error return (build 1 [])
    verify "builder state edge" (case rev of
        EffectTask 4 [2,0] _:Task 3 _ _:EffectTask 2 [1] _:Task 1 [0] _:[] -> True
        _ -> False)
    steps <- either error return (compileTasks [0] [] (reverse rev))
    before <- readIORef ref
    verify "initialization is inert" (null before)
    sequence_ steps
    sequence_ steps
    actual <- readIORef ref
    verify "persistent ordered effects" (actual == [1,2,3,1,2,3])
    putStrLn "M734 EFFECT ROOTS: 9/9 PASS"
