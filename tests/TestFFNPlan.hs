module TestFFNPlan (testFFNPlan) where
import Model.FFNPlan
import Runtime.ModelPlan
import Runtime.Memory
import Model.Transformer
import GGUF.Architecture
import Data.IORef
import Control.Monad (unless)

testFFNPlan :: IO ()
testFFNPlan = do
    testDAG
    testMemory
    testSlotOrder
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

-- Model FFN logical values: x, norm, gate, up, hidden, down, residual.
-- This is a logical analysis, not a physical binding of in-place operations.
testMemory :: IO ()
testMemory = do
    let nodes = [(1,[0]),(2,[1]),(3,[1]),(4,[2,3]),(5,[4]),(6,[0,5])]
        ranges = liveRanges [0] [6] nodes
        expected = [LiveRange 0 0 6, LiveRange 1 1 3, LiveRange 2 2 4,
                    LiveRange 3 3 4, LiveRange 4 4 5, LiveRange 5 5 6, LiveRange 6 6 7]
        check ok = unless ok (error "M724 memory contract")
        reject result = case result of
            Left _ -> return ()
            Right _ -> error "invalid workspace accepted"
    check (ranges == expected)
    check (liveRanges [0] [0,1,1] [(1,[0,0])] == [LiveRange 0 0 2,LiveRange 1 1 2])
    check (planWorkspace [(LiveRange 1 1 2,32),(LiveRange 2 2 3,32),(LiveRange 3 3 4,16)]
        == Right (64,[(1,0),(2,32),(3,0)]))
    check (planWorkspace [(LiveRange 1 1 1,16),(LiveRange 2 2 2,32)] == Right (48,[(1,0),(2,16)]))
    check (planWorkspace [] == Right (0,[]))
    reject (planWorkspace [(LiveRange 1 2 1,32)])
    reject (planWorkspace [(LiveRange 1 1 2,0)])
    reject (planWorkspace [(LiveRange 1 1 2,32),(LiveRange 1 2 3,32)])
    reject (planWorkspace [(LiveRange 1 2 3,32),(LiveRange 2 1 2,32)])
    live <- either error return (liveTasks [0] [2] [Task 1 [0] (),Task 2 [1] (),Task 3 [0] ()])
    check (liveRanges [0] [2] [(i,ds) | Task i ds _ <- live] == [LiveRange 0 0 1,LiveRange 1 1 2,LiveRange 2 2 3])
    putStrLn "M724 MEMORY: 10/10 PASS"

-- Exercise the same first-fit transitions used directly by StorageCPU.
testSlotOrder :: IO ()
testSlotOrder = do
    let slots = [(32,4,2),(16,16,3),(0,16,1)]
        check ok = unless ok (error "first-fit order or capacity changed")
    check (allocateSlot 36 slots 4 8 8 == (16,36,[(16,16,8),(32,4,2),(0,16,1)]))
    check (allocateSlot 36 slots 3 8 8 == (0,36,[(0,16,8),(32,4,2),(16,16,3)]))
    check (allocateSlot 36 slots 1 2 4 == (36,40,(36,4,2):slots))
    let ranges = [(LiveRange 9 0 2,8),(LiveRange 2 0 0,4),(LiveRange 5 1 1,2)]
    check (planWorkspace ranges == Right (12,[(9,0),(2,8),(5,8)]))
    check (planWorkspace (ranges ++ [(LiveRange 9 2 2,1)]) == Left "workspace: duplicate value")
    check (planWorkspace [(LiveRange 0 0 0,maxBound),(LiveRange 1 1 1,1)] ==
           Left "workspace: overflow")
    putStrLn "C3.4.3 SLOT ORDER: 6/6 PASS"
