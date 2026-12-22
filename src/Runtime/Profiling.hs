{-# LANGUAGE ForeignFunctionInterface #-}
module Runtime.Profiling (profileOps) where
import Model.TransformerTypes
import System.Environment (lookupEnv)
import Data.IORef
import Data.Int (Int64)
import Control.Monad (unless)
foreign import ccall "mt455_now_ns" now :: IO Int64

profileOps :: TransformerOps w b -> IO (TransformerOps w b, IO [(String,Integer)], String -> IO () -> IO ())
profileOps ops = do
    enabled <- lookupEnv "MT_PROFILE"
    if enabled /= Just "1" then return (ops, return [], \_ action -> action) else do
        let names = ["embedding","weight_read","copy","residual","rms","head_norm","rope","attention_kv","gate","prepare","qkv","attn_output","ffn_gate_up","ffn_down","lm_head","other_projection"]
        refs <- mapM (\_ -> newIORef (0,0)) names
        let timed i action = do
                a <- now
                action
                b <- now
                unless (a >= 0 && b >= a) (ioError (userError "profile clock failed"))
                let ref = refs !! i
                (n,t) <- readIORef ref
                let n' = n+1; t' = t+toInteger (b-a)
                n' `seq` t' `seq` writeIORef ref (n',t')
            projection name
                | name `elem` ["attn_q","attn_k","attn_v"] = 10
                | name == "attn_output" = 11
                | name `elem` ["ffn_gate","ffn_up"] = 12
                | name == "ffn_down" = 13
                | otherwise = 15
            snapshot = do
                values <- mapM readIORef refs
                return (concat [ [("cpu_"++name++"_calls",n),("cpu_"++name++"_ns",t)] | (name,(n,t)) <- zip names values ])
        return (ops
            { opEmbedding = \a b c -> timed 0 (opEmbedding ops a b c)
            , opReadWeight = \a b -> timed 1 (opReadWeight ops a b)
            , opCopy = \a b c -> timed 2 (opCopy ops a b c)
            , opAdd = \a b c -> timed 3 (opAdd ops a b c)
            , opRms = \a b c d -> timed 4 (opRms ops a b c d)
            , opHeadNorm = \a b c d e -> timed 5 (opHeadNorm ops a b c d e)
            , opRotate = \a b c d -> timed 6 (opRotate ops a b c d)
            , opAttention = \a b c d e f -> timed 7 (opAttention ops a b c d e f)
            , opGate = \a b c -> timed 8 (opGate ops a b c)
            , opPrepare = \a b -> timed 9 (opPrepare ops a b)
            , opProject = \a b c d e f -> timed (projection c) (opProject ops a b c d e f)
            , opOutput = \a b c d -> timed 14 (opOutput ops a b c d)
            }, snapshot, \name -> timed (projection name))
