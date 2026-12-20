module TestFFNPlan (testFFNPlan) where
import Model.FFNPlan
import Runtime.ModelPlan
import Model.Transformer
import GGUF.Architecture
import Data.IORef
import Control.Monad (unless)

testFFNPlan :: IO ()
testFFNPlan = do
    testDAG
    ref <- newIORef ([] :: [String])
    let logOp msg = modifyIORef ref (\xs -> xs ++ [msg])
        unused = error "unexpected operation"
        ops = TransformerOps unused
            (\w b -> logOp ("read:" ++ w ++ ":" ++ b))
            (\n a b -> logOp ("copy:" ++ show n ++ ":" ++ a ++ ":" ++ b))
            unused
            (\n e a b -> logOp ("rms:" ++ show n ++ ":" ++ a ++ ":" ++ b) >> unless (e == 0.001) (error "epsilon"))
            unused unused unused
            (\n a b -> logOp ("gate:" ++ show n ++ ":" ++ a ++ ":" ++ b))
            (\n b -> logOp ("prepare:" ++ show n ++ ":" ++ b))
            (\i pos name w a b -> logOp (show i ++ ":" ++ show pos ++ ":" ++ name ++ ":" ++ w ++ ":" ++ a ++ ":" ++ b))
            unused unused
        s = ModelSpec Llama 32 64 2 4 4 8 128 100 0.001 10000
        weights = LayerWeights "an" "aq" "ak" "av" "ao" "fn" "fg" "fu" "fd" Nothing
        buffers = TransformerBuffers "x" "z" "w" "vb" "ab" "qb" "kb" "y" "g" "u" "logits"
        trace name n b = logOp ("trace:" ++ name ++ ":" ++ show n ++ ":" ++ b)
        expected pos = let p = "1:" ++ show pos ++ ":" in
            ["read:fn:w", "copy:32:x:z", "rms:32:w:z", "trace:input:32:z",
             "prepare:32:z", p ++ "ffn_gate:fg:z:g", p ++ "ffn_up:fu:z:u",
             "trace:gate:64:g", "trace:up:64:u", "gate:64:g:u", "trace:hidden:64:g",
             "prepare:64:g", p ++ "ffn_down:fd:g:y", "trace:down:32:y", "add:32:y:x"]
        boundOps = ops { opAdd = \n a b -> logOp ("add:" ++ show n ++ ":" ++ a ++ ":" ++ b) }
        reject result = case result of
            Left _ -> return ()
            Right _ -> error "invalid FFN plan accepted"
    reject (prepareFFN (s { embeddingDim = 0 }) 1 weights boundOps buffers)
    reject (prepareFFN (s { feedForwardDim = 0 }) 1 weights boundOps buffers)
    reject (prepareFFN (s { epsilon = 0 }) 1 weights boundOps buffers)
    plan <- either error return (prepareFFN s 1 weights boundOps buffers)
    before <- readIORef ref
    unless (null before) (error "FFN preparation executed operations")
    runFFN plan 3 trace
    runFFN plan 9 trace
    actual <- readIORef ref
    unless (actual == expected 3 ++ expected 9) (error "FFN plan execution mismatch")
    putStrLn "M713 FFN PLAN CONTRACT: PASS"

-- Shared producer, repeated operands, multiple outputs, and dead branch.
testDAG :: IO ()
testDAG = do
    ref <- newIORef ([] :: [Int])
    let task i ds = Task i ds (modifyIORef ref (++ [i]))
        tasks = [task 1 [0], task 2 [1], task 3 [1],
                 task 4 [2,3,3], task 5 [0]]
        reject result = case result of
            Left _ -> return ()
            Right _ -> error "invalid DAG accepted"
    plan <- either error return (compileTasks [0] [4,3,4] tasks)
    sequence_ plan
    sequence_ plan
    actual <- readIORef ref
    unless (actual == [1,2,3,4,1,2,3,4]) (error "DAG execution mismatch")
    reject (compileTasks [0] [4] (reverse tasks))
    reject (compileTasks [0] [4] (tasks ++ [task 4 [0]]))
    reject (compileTasks [0] [99] tasks)
    reject (compileTasks [0] [1] [task 1 [1]])
    reject (compileTasks [0,0] [0] [])
    reject (compileTasks [0] [1] [task 1 [99]])
    putStrLn "M722 MODEL DAG: 7/7 PASS"
