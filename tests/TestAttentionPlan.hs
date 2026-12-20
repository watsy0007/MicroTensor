module TestAttentionPlan (testAttentionPlan) where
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
