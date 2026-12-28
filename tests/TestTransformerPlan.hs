module TestTransformerPlan (testTransformerPlan) where

import qualified Compiler.Transformer as C
import Control.Monad (unless)
import Data.IORef
import GGUF.Architecture
import Model.Transformer

testTransformerPlan :: IO ()
testTransformerPlan = do
    let s = ModelSpec Llama 32 64 2 4 2 8 128 100 0.001 10000
        layers = [(0,"a"),(1,"b")]
        invalid result = case result of
            Left _ -> return ()
            Right _ -> error "invalid transformer schedule accepted"
    case C.compile s layers of
        Right (C.Template 32 body tailOps) | body == layers &&
            tailOps == [C.FinalNorm 32 0.001,C.LMHead 32 100] -> return ()
        _ -> error "transformer phase boundary"
    mapM_ invalid [C.compile s (reverse layers), C.compile s (take 1 layers),
        C.compile s [(0,"a"),(0,"b")], C.compile (s {vocabulary=0}) layers,
        C.compile (s {epsilon=0}) layers]
    let check tied = do
            calls <- newIORef []
            let resolve name = modifyIORef calls (++ [name]) >> return name
                emb = "token_embd.weight"
                norm = "output_norm.weight"
                out = "output.weight"
            result <- prepareEndpoints (transformerPlan s tied) resolve
            seen <- readIORef calls
            unless (result == (emb,norm,if tied then emb else out) &&
                seen == (if tied then [emb,norm] else [emb,out,norm]))
                (error "output weight resolution")
    mapM_ check [True,False]
    let shape = s {architecture=Qwen3, embeddingDim=64, headDim=128}
    withTransformerBuffers shape (\size use -> use size) $ \(TransformerBuffers x z w v a q k y g u logits) ->
        unless ([x,z,w,v,a,q,k,y,g,u,logits] == [64,64,128,256,512,512,256,64,64,64,100])
            (error "transformer workspace geometry")
    logRef <- newIORef []
    let mark op p = modifyIORef logRef (++ [(op,p)])
        phases = (\p _ -> mark "embed" p,[mark "a",mark "b"],mark "head")
    runPhases phases False 0 (1 :: Integer)
    runPhases phases True 1 (2 :: Integer)
    actual <- readIORef logRef
    unless (actual == [("embed",0),("a",0),("b",0),("embed",1),("a",1),("b",1),("head",1)])
        (error "selective transformer order")
    putStrLn "M11.6 TRANSFORMER PLAN: PASS"
