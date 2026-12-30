module TestTraining where
import qualified Compiler.Plan as P
import qualified Compiler.Training as Stats
import qualified Tensor as T
import qualified TestClassification
import qualified TestFunctionalAttention
import qualified TestTinyTransformer
import qualified TestOptimizer
import qualified StorageCPU as S
import qualified Runtime.Plan as R

import Control.Monad (unless, replicateM)
import qualified MicroTensor as M
import MicroTensor (batchMatmul, matmul, meanAll, permute, sqrt, sumAll)
import Prelude hiding (sqrt)
import MicroTensor.NN (crossEntropy, embedding, linear)
import MicroTensor.Training

ok (Right x) = x
ok (Left e) = error e
reject (Left _) = return ()
reject _ = error "expected rejection"

weights = [("w",[1,1]), ("b",[1])]
inputs = [("x",[2,1]), ("y",[2,1])]
initial = [("w",[0]), ("b",[0])]
batch = [("y",[-1,5]), ("x",[-1,1])]

loss :: Loss
loss get =
    let r = linear (get "w") (get "x") + get "b" - get "y"
    in meanAll (r*r)

-- A bound root feeds a transposed view and a slice with a nonzero offset.
-- Repeated results and the external input must still be copied in order.
fixedOutputs = do
    let plan = ok $ S.compileMany $ do
            x <- T.external [2,2] 0
            a <- T.add x x
            b <- T.transpose a
            c <- T.slice 0 1 1 a
            d <- T.mul a a
            return [x,a,b,c,d,d]
        alloc 0 f = f []
        alloc n f = S.withBuffer 4 $ \b -> alloc (n-1) (f . (b:))
    unless (S.directOutputBytes plan == 16) (error "direct output selection")
    let compact = R.compactWorkspace (S.directRoots plan) plan
    unless (S.arenaElements compact == 4 && S.arenaElements plan == 8)
        (error "direct root still occupies workspace")
    S.withBuffer 4 $ \src -> alloc 6 $ \dst ->
        S.withFixedOutputs (\_ _ _ _ -> return Nothing) True compact [(0,src)] dst $ \session -> do
            S.writeBuffer src [1,2,3,4]
            S.runFixed session
            values <- sequence [S.readBuffer b n | (b,n) <- zip dst [4,4,4,2,4,4]]
            unless (values == [[1,2,3,4],[2,4,6,8],[2,6,4,8],[6,8],[4,16,36,64],[4,16,36,64]])
                (error (show values))
    putStrLn "Fixed output bindings PASS"

-- A nonzero base moves with its slice. Reused allocations stay shared.
alignedSlots = do
    let task i = R.Fused i [6] (R.Load 0)
        view i o = (i,R.View i o [6] [1])
        plan = R.Plan 12 [(task 1,0),(task 2,6),(task 4,6)]
            [view 1 0, view 2 6, (3,R.View 2 8 [2] [1]), view 4 6] [] []
    -- Removing the first slot shifts the slice. Root 4 still needs the
    -- second slot even though its earlier occupant (root 2) is bound.
    case R.compactWorkspace [1,2] plan of
        R.Plan 6 [(_,0),(_,0),(_,0)] [_,_,(3,R.View 2 2 [2] [1]),_] [] [] -> return ()
        _ -> error "invalid compact workspace"
    case R.alignWorkspace plan of
        R.Plan 128 [(_,0),(_,64),(_,64)] [_,_,(3,R.View 2 66 [2] [1]),_] [] [] ->
            putStrLn "Aligned workspace PASS"
        _ -> error "invalid aligned workspace"

-- The token table is also the output projection. Labels only enter the loss.
snapshotForward = do
    let ps = [("table",[3,2])]
        xs = [("tokens",[1,2,3])]
        labels = [("labels",[1,2,3])]
        ws = [("table",[1,0,0,2,1,1])]
        tokens = [("tokens",[1,0,0,0,0,1])]
        batch = ("labels",[0,0,1,1,0,0]):tokens
        logits get = linear (get "table") (matmul (get "tokens") (get "table"))
        objective get = crossEntropy (logits get) (get "labels")
        program = ok (compileSGD 0.1 ps (xs ++ labels) objective)
    before <- forward ps xs logits ws tokens
    unless (ok before == ([1,2,3],[1,0,1,1,2,2])) (error "tied logits")
    forward ps xs (\get -> get "missing") ws tokens >>= reject
    forward ps ps logits ws ws >>= reject
    forward ps xs logits ws [("tokens",[1])] >>= reject
    reject (compileSGD 0.1 ps xs logits)
    baseline <- forward ps (xs ++ labels) objective ws batch
    result <- withSession program ws $ \session -> do
        first <- step session batch
        unless (ok baseline == ([],[ok first])) (error "forward and step loss differ")
        updated <- parameters session
        after <- forward ps xs logits updated tokens
        next <- forward ps (xs ++ labels) objective updated batch
        case ok next of
            ([],[v]) | v < ok first && ok after /= ok before -> return ()
            _ -> error "snapshot loss did not improve"
    ok result `seq` putStrLn "Tied model forward PASS"

-- Interleave two heads in the input and reuse both sides of Q Q^T.
indexedProducts = do
    let ps = [("table",[3,2])]
        xs = [("ids",[1,2,2])]
        ws = [("table",[1,0,0,2,1,1])]
        tokens x = [("ids",[0,1,x,1])]
        scores get =
            let q = permute [0,2,1,3] (embedding (get "table") (get "ids"))
            in batchMatmul q (permute [0,1,3,2] q)
        loss get = sumAll (scores get)
        program = ok (compileSGD 0.01 ps xs loss)
    let left = M.tensor [2,1,3,2] [1..12]
        right = M.tensor [2,2,2,1] [1..8]
        product = batchMatmul (M.expand [2,2,3,2] left) right
    ref <- M.eval product
    native <- forward [] [] (const product) [] []
    unless (ok native == ([2,2,3,1],ok ref)) (error "rectangular batch strides")
    out <- forward ps xs scores ws (tokens 2)
    unless (ok out == ([1,2,2,2],[1,1,1,2,4,4,4,4])) (error (show out))
    grads <- valueAndGrad ps xs loss ws (tokens 2)
    unless (ok grads == (21,[("table",[4,2,0,16,4,2])])) (error (show grads))
    let invalid = [-1,3,0.5,0/0,1/0]
    mapM_ (\x -> forward ps xs scores ws (tokens x) >>= reject) invalid
    result <- withSession program ws $ \session -> do
        mapM_ (\x -> step session (tokens x) >>= reject) invalid
        unchanged <- parameters session
        first <- step session (tokens 2)
        unless (unchanged == ws && first == Right 21) (error "invalid ID changed state")
    ok result `seq` putStrLn "Indexed batched products PASS"

main = do
    indexedProducts
    snapshotForward
    fixedOutputs
    alignedSlots
    let compile = compileSGD 0.25 weights inputs
        program = ok (compile loss)
    -- The duplicate is canonicalized to a producer from the first phase.
    -- The shared producer survives fusion and a dead scalar is pruned.
    let marked = P.compileMarked $ do
            x <- T.external [2] 0
            a <- T.add x x
            f <- T.graphSize
            _ <- T.scalar 8
            b <- T.add x x
            g <- T.graphSize
            c <- T.mul a b
            return ([c],[f,g])
    -- Two banks, scalar loss and one workspace. Fixed outputs need no readback scratch.
    let (plan,phases) = ok marked
        payload = Stats.inspect [[2]] [] [] plan phases
        expected = 2*8 + 4 + 4*toInteger (S.arenaElements plan)
    unless (lookup "session_payload_bytes" payload == Just expected)
        (error "incorrect shared workspace accounting")
    unless (phases == [(2,2,2),(2,1,0),(1,1,1)]) (error "phase remap")
    let stats = inspect program
        metric k = case lookup k stats of
            Just v -> v
            _ -> error k
    unless (metric "parameters" == 2 && metric "slots" == 0 &&
            metric "forward.macs" == 2 && metric "backward.macs" == 2 &&
            metric "output_bytes" == 12 && metric "direct_output_bytes" == 8 &&
            metric "peak_live_bytes" <= metric "arena_bytes" &&
            metric "peak_live_bytes" == maximum [metric (p ++ ".peak_live_bytes") |
                p <- ["forward","backward","optimizer"]])
        (error (show stats))
    putStrLn "Training plan PASS"
    reject (compile (\v -> v "x"))
    reject (compile (\v -> v "missing"))
    reject (compileSGD 0 weights inputs loss)
    reject (compileSGD 1 weights weights loss)
    reject (compileSGD 1 [("bad",[0])] [] (\_ -> 0))
    withSession program [("w",[0]),("w",[0])] parameters >>= reject
    g <- valueAndGrad weights inputs loss (reverse initial) batch
    unless (ok g == (13,[("w",[-6]),("b",[-4])])) (error (show g))
    let tied v = v "a" * v "a" + v "a" * v "b"
    shared <- valueAndGrad [("a",[]),("b",[]),("c",[])] [] tied
        [("a",[2]),("b",[2]),("c",[2])] []
    unless (ok shared == (8,[("a",[6]),("b",[2]),("c",[0])])) (error (show shared))
    -- Finite loss at zero, infinite derivative. Do not commit either weight.
    let singular v = meanAll (sqrt (v "w") + v "b")
    guarded <- withSession (ok (compileSGD 1 weights [] singular)) initial $ \s -> do
        step s [] >>= reject
        parameters s
    unless (ok guarded == initial) (error "partial update")
    -- One infinite gradient in the second SIMD block must reject the whole step.
    let wide = [("w",[33]),("b",[1])]
        start = [("w",replicate 31 1 ++ [0,1]),("b",[0])]
    unchanged <- withSession (ok (compileSGD 1 wide [] singular)) start $ \s -> do
        step s [] >>= reject
        parameters s
    unless (ok unchanged == start) (error "partial vector update")
    -- Rectangular weight matrix, two output channels and broadcast bias.
    let dims = [("w",[2,3]),("b",[2])]
        dataDims = [("x",[2,3]),("y",[2,2])]
        dataRows = [("x",[1,2,3,4,5,6]),("y",[2,4,6,8])]
        zeros = [("w",replicate 6 0),("b",[0,0])]
    matrixGrad <- valueAndGrad dims dataDims loss zeros dataRows
    unless (ok matrixGrad == (30,[("w",[-13,-17,-21,-18,-24,-30]),("b",[-4,-6])]))
        (error (show matrixGrad))
    result <- withSession program initial $ \s -> do
        first <- step s batch
        p <- parameters s
        unless (ok first == 13 && p == [("w",[1.5]),("b",[1])]) (error (show p))
        step s [("x",[0]),("y",[1,2])] >>= reject
        step s [("x",[0,0]),("y",[0,0/0])] >>= reject
        p' <- parameters s
        unless (p == p') (error "rejected step changed parameters")
        ys <- replicateM 19 (step s batch)
        let losses = map ok (first:ys)
        final <- parameters s
        unless (and (zipWith (>) losses (tail losses)) && last losses < 1e-9)
            (error (show losses))
        case final of
            [("w",[w]),("b",[b])] | abs (w-3) < 1e-5 && abs (b-2) < 1e-5 ->
                putStrLn ("SGD 20 steps: " ++ show (head losses,last losses,final))
            _ -> error (show final)
    ok result `seq` return ()
    fresh <- withSession program initial $ \s -> do
        step s [("x",[1,1]),("y",[2,2])]
        step s batch
    unless (ok (ok fresh) == 5) (error (show fresh))
    native <- withSession program initial $ \s ->
        S.withBuffer 2 $ \x -> S.withBuffer 2 $ \y -> S.withBuffer 1 $ \small -> do
            S.writeBuffer x [-1,1]
            S.writeBuffer y [-1,5]
            stepBuffers s [("x",small),("y",y)] >>= reject
            stepBuffers s [("x",x),("x",x)] >>= reject
            r <- stepBuffers s [("y",y),("x",x)]
            ws <- parameters s
            unless (r == Right 13 && ws == [("w",[1.5]),("b",[1])]) (error "native batch")
    ok native `seq` putStrLn "Buffer batch PASS"
    TestClassification.run
    TestFunctionalAttention.run
    TestTinyTransformer.run
    TestOptimizer.run
    putStrLn "Training PASS"
