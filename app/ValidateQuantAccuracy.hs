module ValidateQuantAccuracy where
import GGUF.Architecture (readSpec, embeddingDim, feedForwardDim, epsilon)
import GGUF.Mapped (withMappedModel, mappedDescriptor)
import GGUF.Storage
import GGUF.Operations
import GGUF.Activation
import GGUF.Backend
import GGUF.Tensor (GGMLType(Q8_0))
import ValidateAttention (norm, emit)
import Control.Monad (forM_, unless)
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
            an <- open "attn_norm"
            fn <- open "ffn_norm"
            qw <- open "attn_q"; kw <- open "attn_k"; vw <- open "attn_v"
            gate <- open "ffn_gate"; up <- open "ffn_up"; down <- open "ffn_down"
            unless (all (\v -> storageType (viewLayout v) == Q8_0) [qw,kw,vw,gate,up,down]) (ioError (userError "expected Q8_0 projections"))
            fb <- selectBackend FloatActivation
            ib <- selectBackend Int8Activation
            putStrLn ("float_backend=" ++ backendName fb)
            putStrLn ("int_backend=" ++ backendName ib)
            let cap = maximum (f:d:map (rowCount . viewLayout) [qw,kw,vw])
            withActivationWorkspace (max d f) $ \ws ->
                withFloatBuffer d $ \x -> withFloatBuffer d $ \w ->
                withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
                withFloatBuffer cap $ \a -> withFloatBuffer cap $ \b -> do
                    let compare name v inp = do
                            floatMatVecInto fb v inp a
                            quantizedMatVecInto ib v ws b
                            let n = rowCount (viewLayout v)
                            emit (name ++ "_float") n a
                            emit (name ++ "_int") n b
                    forM_ [0,1,17] $ \token -> do
                        putStrLn ("token=" ++ show token)
                        embeddingLookup emb token x
                        readRowInto an 0 w
                        norm d 1 (epsilon s) w x
                        quantizeInto d x ws
                        compare "q" qw x; compare "k" kw x; compare "v" vw x
                        embeddingLookup emb token x
                        readRowInto fn 0 w
                        norm d 1 (epsilon s) w x
                        quantizeInto d x ws
                        compare "gate" gate x; compare "up" up x
                        floatMatVecInto fb gate x g
                        floatMatVecInto fb up x u
                        withBufferPtr g $ \gp -> withBufferPtr u $ \uptr ->
                            forM_ [0..fromInteger f-1] $ \i -> do
                                z <- peekElemOff gp i
                                v <- peekElemOff uptr i
                                let e = exp (if z >= 0 then negate z else z)
                                    h = if z >= 0 then z/(1+e) else z*e/(1+e)
                                pokeElemOff gp i (h*v)
                        quantizeInto f g ws
                        compare "down" down g
        _ -> ioError (userError "usage: validate-quant-accuracy MODEL.gguf")
