module ValidateFFN where
import GGUF.Architecture (readSpec, embeddingDim, feedForwardDim, epsilon)
import GGUF.Mapped (withMappedModel, mappedDescriptor)
import GGUF.Storage
import GGUF.Operations
import GGUF.Activation
import GGUF.Backend
import ValidateAttention (norm, emit)
import Control.Monad (forM_)
import Foreign.Storable (peekElemOff, pokeElemOff)
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path $ \m -> do
            s <- readSpec (mappedDescriptor m)
            let d = embeddingDim s; f = feedForwardDim s
                open name = openStorageView m ("blk.0." ++ name ++ ".weight")
            emb <- openStorageView m "token_embd.weight"
            fn <- open "ffn_norm"
            gate <- open "ffn_gate"
            up <- open "ffn_up"
            down <- open "ffn_down"
            backend <- selectBackend FloatActivation
            putStrLn ("backend=" ++ backendName backend)
            withFloatBuffer d $ \x -> withFloatBuffer d $ \w ->
                withFloatBuffer f $ \g -> withFloatBuffer f $ \u -> withFloatBuffer d $ \y -> do
                    embeddingLookup emb 0 x
                    readRowInto fn 0 w
                    norm d 1 (epsilon s) w x
                    emit "input" d x
                    floatMatVecInto backend gate x g
                    floatMatVecInto backend up x u
                    emit "gate" f g
                    emit "up" f u
                    withBufferPtr g $ \gp -> withBufferPtr u $ \uptr ->
                        forM_ [0..fromInteger f-1] $ \i -> do
                            a <- peekElemOff gp i
                            b <- peekElemOff uptr i
                            let e = exp (if a >= 0 then negate a else a)
                                z = if a >= 0 then a/(1+e) else a*e/(1+e)
                            pokeElemOff gp i (z*b)
                    emit "hidden" f g
                    floatMatVecInto backend down g y
                    emit "down" d y
        _ -> ioError (userError "usage: validate-ffn MODEL.gguf")
