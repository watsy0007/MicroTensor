module GenerateCompact where
import Checkpoint
import KVCache
import Llama
import CompactTokenizer
import Sampler
import System.Environment (getArgs)
import ByteOutput (putBytes)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [model,tok,prompt,steps,temp,k,p,seed] -> withCheckpoint model $ \c w bs -> withTokenizer tok (vocabSize c) $ \t -> do
            ids <- encode t prompt
            let n=read steps :: Int; cfg=Sampling (read temp) (read k) (read p)
            unless (not (null ids) && n>=0 && length ids<=contextLength c) (error "invalid prompt or steps")
            withDecoder c w bs $ \d -> do
                let count = min n (contextLength c-length ids)
                if count == 0 then mapM_ (prefillToken d) ids else do
                    mapM_ (prefillToken d) (init ids)
                    emit t d cfg (read seed) (last ids) count
            putBytes "\n"
        _ -> error "usage: generate MODEL TOKENIZER PROMPT STEPS TEMP TOP_K TOP_P SEED"
  where
    emit _ _ _ _ _ 0 = return ()
    emit t d cfg seed prev n = do
        (i,s) <- decodeSample d cfg seed prev
        if i==2 then return () else do
            piece t prev i >>= putBytes
            emit t d cfg s i (n-1)
