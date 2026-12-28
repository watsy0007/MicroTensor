module TestAttentionPlan (testAttentionPlan) where
import qualified Compiler.Attention as C
import Model.AttentionExpression (AttentionProjection(..))
import qualified Runtime.ModelPlan as MP
import Control.Exception (IOException, try)
import Model.AttentionPlan
import Model.FFNPlan
import Model.LayerPlan
import Model.LayerGraph (Role(..), checkBindings)
import Runtime.Memory (LiveRange(..))
import Model.TransformerTypes
import GGUF.Architecture
import Data.IORef
import Control.Monad (unless)

testAttentionPlan :: IO ()
testAttentionPlan = do
    testTemplate
    mapM_ check [False,True]
    case checkBindings [(0,X),(1,X)] [] [LiveRange 0 0 2, LiveRange 1 1 3] of
        Left _ -> return ()
        Right _ -> error "overlapping layer workspace accepted"
    putStrLn "M735 LAYER CONTRACT: 3/3 PASS"
    putStrLn "M733 ATTENTION SCHEDULING CONTRACT: 2/2 PASS"
  where
    check hasNorm = do
        ref <- newIORef ([] :: [String])
        let record msg = modifyIORef ref (++ [msg])
            unused = error "unexpected attention operation"
            s = ModelSpec (if hasNorm then Qwen3 else Llama)
                (if hasNorm then 24 else 32) 64 2 4 2 8 128 100 0.001 10000
            d = show (embeddingDim s)
            weights = LayerWeights "an" "aq" "ak" "av" "ao" "fn" "fg" "fu" "fd"
                (if hasNorm then Just ("qn","kn") else Nothing)
            buffers = TransformerBuffers "x" "z" "w" "vb" "ab" "qb" "kb" "y" "g" "u" "logits"
            ops = TransformerOps unused
                (\w b -> record ("read:" ++ w ++ ":" ++ b))
                (\n a b -> record ("copy:" ++ show n ++ ":" ++ a ++ ":" ++ b))
                (\n a b -> record ("add:" ++ show n ++ ":" ++ a ++ ":" ++ b))
                (\n _ a b -> record ("rms:" ++ show n ++ ":" ++ a ++ ":" ++ b))
                (\k h _ a b -> record ("head:" ++ show k ++ ":" ++ show h ++ ":" ++ a ++ ":" ++ b))
                (\_ pos h b -> record ("rope:" ++ show pos ++ ":" ++ show h ++ ":" ++ b))
                (\i pos a b v y -> record ("attend:" ++ show i ++ ":" ++ show pos ++ ":" ++ a ++ ":" ++ b ++ ":" ++ v ++ ":" ++ y))
                (\n a b -> record ("gate:" ++ show n ++ ":" ++ a ++ ":" ++ b))
                (\n b -> record ("prepare:" ++ show n ++ ":" ++ b))
                (\i pos name w a b -> record (show i ++ ":" ++ show pos ++ ":" ++ name ++ ":" ++ w ++ ":" ++ a ++ ":" ++ b))
                unused (\name n b -> record (name ++ ":" ++ show n ++ ":" ++ b))
            expected pos = let p = "1:" ++ show pos ++ ":"; t = show pos in
                ["read:an:w", "copy:" ++ d ++ ":x:z", "rms:" ++ d ++ ":w:z",
                 "prepare:" ++ d ++ ":z", p ++ "attn_q:aq:z:qb", p ++ "attn_k:ak:z:kb", p ++ "attn_v:av:z:vb"] ++
                (if hasNorm then ["read:qn:w","head:8:4:w:qb","read:kn:w","head:8:2:w:kb"] else []) ++
                ["rope:" ++ t ++ ":4:qb", "rope:" ++ t ++ ":2:kb", "attend:1:" ++ t ++ ":qb:kb:vb:ab",
                 "prepare:32:ab", p ++ "attn_output:ao:ab:y", "add:" ++ d ++ ":y:x"]
        plan <- either error return (prepareAttentionPlan s 1 weights ops buffers)
        let wrong = weights { qkNorm = if hasNorm then Nothing else Just ("qn","kn") }
        mapM_ expectLeft [prepareAttentionPlan s 1 wrong ops buffers,
                          prepareAttentionPlan s 2 weights ops buffers]
        mapM_ (\p -> do
            r <- try (runAttentionPlan plan p) :: IO (Either IOException ())
            expectLeft r) [-1,128]
        before <- readIORef ref
        unless (null before) (error "attention preparation executed operations")
        runAttentionPlan plan 3
        runAttentionPlan plan 9
        actual <- readIORef ref
        unless (actual == expected (3 :: Integer) ++ expected (9 :: Integer))
            (error ("attention scheduling mismatch: " ++ show actual))

        ffn <- either error return (prepareFFN s 1 weights ops buffers)
        unified <- either error return (prepareLayerPlan s 1 weights ops buffers)
        still <- readIORef ref
        unless (still == actual) (error "layer preparation executed operations")
        let trace name n b = record (name ++ ":" ++ show n ++ ":" ++ b)
            split pos = do
                runAttentionPlan plan pos
                opEmit ops (show pos ++ "_attn_1") (embeddingDim s) "x"
                runFFN ffn pos trace
        writeIORef ref []
        mapM_ split [3,9]
        reference <- readIORef ref
        writeIORef ref []
        mapM_ (\pos -> runLayerPlan unified pos trace) [3,9]
        result <- readIORef ref
        unless (result == reference) (error "unified layer operation order mismatch")

expectLeft :: Either a b -> IO ()
expectLeft (Left _) = return ()
expectLeft _ = error "invalid attention plan accepted"

testTemplate :: IO ()
testTemplate = do
    let s = ModelSpec Qwen3 24 64 2 4 2 8 128 100 0.001 10000
    t <- either error return (C.compile s)
    let ts = C.tasks t
        projections = [(kind,d,n) | MP.Task _ _ (C.Project kind d n) <- ts]
    unless (C.capacity t == 128 && projections ==
            [(Query,24,32),(Key,24,16),(Value,24,16),(Output,32,24)])
        (error "attention projection geometry")
    live <- either error return (MP.liveTasks [0] [] ts)
    case reverse live of
        MP.EffectTask _ [q,k,v] C.Prefix : MP.Task kr _ (C.Rotate 2) :
            MP.Task qr _ (C.Rotate 4) : MP.Task _ _ (C.HeadNorm Key 2) :
            MP.Task _ _ (C.HeadNorm Query 4) : MP.Task vr _ (C.Project Value _ _) : _
            | q == qr && k == kr && v == vr && length live == 9 && length ts == 11 -> return ()
        _ -> error "attention prefix effect or live dependencies"
    mapM_ expectLeft (map C.compile [s {kvHeads=3},s {headDim=7},s {ropeTheta=0},
        s {context=16777217},s {architecture=Llama},s {context=0}])
    putStrLn "M11.5 ATTENTION TEMPLATE: PASS"
