module Generate where
import Checkpoint
import KVCache
import Llama
import Tokenizer
import Sampler
import ByteOutput (putBytes)
import System.Environment (getArgs)
import System.IO (stdout,hFlush)
import Control.Monad (unless)
main :: IO ()
main = do
    args <- getArgs
    case args of
        [model,tok,prompt,steps,temp,k,p,seed] -> withCheckpoint model $ \c w bs -> do
            t <- loadTokenizer tok (vocabSize c)
            let ids=encode t prompt; n=read steps :: Int; cfg=Sampling (read temp) (read k) (read p)
            unless (n>=0 && length ids<=contextLength c) (error "invalid prompt or steps")
            withDecoder c w bs $ \d -> do
                logits <- prefill d ids
                emit t d cfg (read seed) (last ids) (min n (contextLength c-length ids)) logits
            putStrLn ""
        _ -> error "usage: generate MODEL TOKENIZER PROMPT STEPS TEMP TOP_K TOP_P SEED"
  where
    prefill d [x]=decode d x
    prefill d (x:xs)=decode d x >> prefill d xs
    prefill _ []=error "empty prompt"
    emit _ _ _ _ _ 0 _=return ()
    emit t d cfg seed prev n logits=do
        let (i,s)=sample cfg seed logits
        if i==2 then return () else do
            putBytes (piece t prev i)
            if n==1 then return () else decode d i >>= emit t d cfg s i (n-1)
