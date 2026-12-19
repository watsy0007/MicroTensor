{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Forward (forwardSingle, forwardSequence, forwardSequenceMode, forwardSequenceExperiment, PrecisionPolicy(..), DecoderSession, withDecoderSession, withDecoderSessionLogged, prefill, decodeToken, decoderPosition, decoderCapacity, resetDecoder) where
import GGUF.Architecture
import GGUF.Mapped (MappedModel, mappedDescriptor)
import GGUF.Model (lookupTensor)
import GGUF.Storage (StorageView, openStorageView, viewLayout, storageType, rowWidth, rowCount)
import GGUF.Tensor (GGMLType(Q8_0))
import GGUF.Operations
import GGUF.Activation (floatMatVecInto, withActivationWorkspace, withActivationWorkspaceMode, quantizeInto, quantizedMatVecInto)
import GGUF.Backend
import Control.Monad (forM_, unless)
import Backend.CPU
import Backend.TransformerCPU
import Runtime.Session
import Foreign.Storable (peekElemOff, pokeElemOff)

-- Position zero, one token, no cache. Softmax of a single score is one.
-- Q/K and their norms are validated separately in M4.3.3.
forwardSingle :: MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSingle m token emit = do
    let desc = mappedDescriptor m
        tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    s <- readSpec desc
    unless (null (validateWeights desc (expectedWeights s tied))) (ioError (userError "invalid model schema"))
    unless (token >= 0 && token < vocabulary s) (ioError (userError "invalid token"))
    let d = embeddingDim s; f = feedForwardDim s; k = headDim s
        q = heads s*k; v = kvHeads s*k
        open = openStorageView m
    emb <- open "token_embd.weight"
    out <- if tied then return emb else open "output.weight"
    finalNorm <- open "output_norm.weight"
    backend <- selectBackend FloatActivation
    putStrLn ("backend=" ++ backendName backend)
    withFloatBuffer d $ \x -> withFloatBuffer d $ \z -> withFloatBuffer d $ \w ->
        withFloatBuffer v $ \vb -> withFloatBuffer q $ \ab ->
        withFloatBuffer d $ \y -> withFloatBuffer f $ \g -> withFloatBuffer f $ \u ->
        withFloatBuffer (vocabulary s) $ \logits -> do
            embeddingLookup emb token x
            emit "embedding" d x
            forM_ [0..blocks s-1] $ \i -> do
                let layer name = open ("blk." ++ show i ++ "." ++ name ++ ".weight")
                    normalize name = do
                        nw <- layer name
                        readRowInto nw 0 w
                        copy d x z
                        rms d (epsilon s) w z
                    project name inp dst = do
                        weight <- layer name
                        floatMatVecInto backend weight inp dst
                normalize "attn_norm"
                project "attn_v" z vb
                -- Consecutive query heads share one KV head (GQA).
                withBufferPtr vb $ \vp -> withBufferPtr ab $ \ap ->
                    forM_ [0..fromInteger q-1] $ \j -> do
                        let h = fromInteger k; group = fromInteger (heads s `div` kvHeads s)
                            ix = ((j `div` h) `div` group)*h + j `mod` h
                        a <- peekElemOff vp ix
                        pokeElemOff ap j a
                project "attn_output" ab y
                add d y x
                emit ("attn_" ++ show i) d x
                normalize "ffn_norm"
                project "ffn_gate" z g
                project "ffn_up" z u
                withBufferPtr g $ \gp -> withBufferPtr u $ \up ->
                    forM_ [0..fromInteger f-1] $ \j -> do
                        a <- peekElemOff gp j
                        b <- peekElemOff up j
                        let e = exp (negate (abs a)); h = if a >= 0 then a/(1+e) else a*e/(1+e)
                        pokeElemOff gp j (h*b)
                project "ffn_down" g y
                add d y x
                emit ("layer_" ++ show i) d x
            readRowInto finalNorm 0 w
            rms d (epsilon s) w x
            emit "final_norm" d x
            floatMatVecInto backend out x logits
            emit "logits" (vocabulary s) logits

forwardSequence :: MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequence = forwardSequenceMode FloatActivation

forwardSequenceMode :: ComputeMode -> MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequenceMode mode = forwardSequenceExperiment mode StrictPrecision False


forwardSequenceExperiment :: ComputeMode -> PrecisionPolicy -> Bool -> MappedModel -> [Integer] -> (String -> Integer -> FloatBuffer -> IO ()) -> IO ()
forwardSequenceExperiment mode policy probe m tokens emit =
    withSession putStrLn mode policy probe m (toInteger (length tokens)) emit $ \session -> do
        prefill session tokens

withDecoderSession :: ComputeMode -> MappedModel -> Integer -> (String -> Integer -> FloatBuffer -> IO ()) -> (DecoderSession -> IO a) -> IO a
withDecoderSession = withDecoderSessionLogged putStrLn

withDecoderSessionLogged
    :: (String -> IO ())
    -> ComputeMode
    -> MappedModel
    -> Integer
    -> (String -> Integer -> FloatBuffer -> IO ())
    -> (DecoderSession -> IO a)
    -> IO a
withDecoderSessionLogged logger mode =
    withSession logger mode StrictPrecision False
