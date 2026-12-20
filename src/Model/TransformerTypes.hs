module Model.TransformerTypes where
import GGUF.Architecture (ModelSpec)

-- Pure logical weight bindings; the same record holds resolved backend views.
data LayerWeights w = LayerWeights
    { attnNorm :: w, attnQ :: w, attnK :: w, attnV :: w, attnOutput :: w
    , ffnNorm :: w, ffnGate :: w, ffnUp :: w, ffnDown :: w
    , qkNorm :: Maybe (w,w)
    }
-- Backend operations are bound once per prepared session. Projection receives
-- a layer index for precision policy; preparation may cache quantized input.
data TransformerOps w b = TransformerOps
    { opEmbedding :: w -> Integer -> b -> IO ()
    , opReadWeight :: w -> b -> IO ()
    , opCopy :: Integer -> b -> b -> IO ()
    , opAdd :: Integer -> b -> b -> IO ()
    , opRms :: Integer -> Double -> b -> b -> IO ()
    , opHeadNorm :: Integer -> Integer -> Double -> b -> b -> IO ()
    , opRotate :: ModelSpec -> Integer -> Integer -> b -> IO ()
    , opAttention :: Integer -> Integer -> b -> b -> b -> b -> IO ()
    , opGate :: Integer -> b -> b -> IO ()
    , opPrepare :: Integer -> b -> IO ()
    , opProject :: Integer -> Integer -> String -> w -> b -> b -> IO ()
    , opOutput :: Integer -> w -> b -> b -> IO ()
    , opEmit :: String -> Integer -> b -> IO ()
    }

-- Logical workspace roles. Physical allocation and KV state belong to backend.
data TransformerBuffers b = TransformerBuffers b b b b b b b b b b b
