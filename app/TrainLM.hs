{-# LANGUAGE ForeignFunctionInterface #-}
module TrainLM where

import Control.Exception (bracket)
import Control.Monad (foldM, unless, when)
import Data.Int (Int64)
import Foreign.C.String (CString, withCString)
import Foreign.Marshal.Array (allocaArray, peekArray)
import Foreign.Ptr (Ptr, nullPtr)
import System.Environment (getArgs)
import System.IO (hFlush, stdout)
import Expr (Expr(Ref), lower)
import MicroTensor (share, tensor)
import MicroTensor.NN (crossEntropy)
import MicroTensor.Training
import MicroTensor.Transformer
import qualified StorageCPU as S
import Tensor (external)

foreign import ccall "mt_lm_open" openCorpus :: CString -> CString -> Int64 -> Int64 -> Ptr Int64 -> IO (Ptr ())
foreign import ccall "mt_lm_close" closeCorpus :: Ptr () -> IO ()
foreign import ccall "mt_lm_char" codepoint :: Ptr () -> Int64 -> IO Int64
foreign import ccall "mt_lm_batch" gather :: Ptr () -> Int64 -> Int64 -> Ptr Float -> Ptr Float -> IO Int64
foreign import ccall "mt455_now_ns" now :: IO Int64

-- The default retains the M14 tag. Scale combines width and context.
presets :: Int -> [(String,(Int,Config))]
presets vocab =
    let tiny = Config 32 64 2 4 2 vocab 16 1e-5 10000
    in [("tiny",(2,tiny)),
        ("wide",(2,tiny { modelDim = 64, hiddenDim = 128 })),
        ("deep",(2,tiny { layerCount = 4 })),
        ("long",(2,tiny { contextLength = 64 })),
        ("batch",(8,tiny)),
        ("scale",(2,tiny { modelDim = 128, hiddenDim = 256, contextLength = 64 }))]

objective :: Config -> Loss
objective cfg get = share (transformer cfg get (get "tokens")) $ \logits ->
    crossEntropy logits (get "labels")

require (Right x) = x
require (Left e) = error e
report s = putStrLn s >> hFlush stdout

-- Compile one forward plan per snapshot. Validation windows cover each
-- held-out transition exactly once and never advance the training session.
validate batch cfg fields session load batches x y n = do
    weights <- parameters session
    let width = contextLength cfg
        plan = S.compileMany $ do
            tokens <- external [batch,width] 0
            labels <- external [batch,width,vocabSize cfg] 1
            let get "tokens" = Ref tokens
                get "labels" = Ref labels
                get name = case (lookup name fields,lookup name weights) of
                    (Just dims,Just xs) -> tensor dims xs
                    _ -> error name
            loss <- lower (objective cfg get)
            return [loss]
    S.withPersistentBindings (require plan) [(0,x),(1,y)] $ \predict -> do
        let measure acc i = do
                load (-i)
                values <- S.runPersistent predict
                let total = acc + realToFrac (head values) :: Double
                total `seq` return total
        total <- foldM measure 0 [1..batches]
        let loss = total / fromIntegral batches
        unless (loss >= 0 && not (isInfinite loss)) (error "invalid validation loss")
        report ("step=" ++ show n ++ " val_loss=" ++ show loss ++ " val_ppl=" ++ show (exp loss))

setup :: Int -> Config -> (Schema,Program)
setup batch cfg =
    let width = contextLength cfg
        vocab = vocabSize cfg
        fields = require (schema cfg)
        inputs = [("tokens",[batch,width]),("labels",[batch,width,vocab])]
        rule = AdamW 0.003 0.9 0.999 1e-8 0.01
    in (fields,require (compile rule fields inputs (objective cfg)))

checkpointTag :: String -> Config -> Int -> [Int64] -> [Int64] -> String
checkpointTag name cfg seed info alphabet = prefix ++ show (cfg,seed,info,alphabet)
  where prefix = if name == "tiny" then "char-lm-v1:" else "char-lm-v2:" ++ name ++ ":"

-- Force the plan before reporting startup time. The static metrics walk
-- the unpadded plan separately and are excluded from all step timings.
describe program = do
    begin <- now
    end <- program `seq` now
    unless (begin >= 0 && end >= begin) (error "invalid compile clock")
    report ("profile.compile_ns=" ++ show (end-begin))
    mapM_ (\(k,v) -> report ("plan." ++ k ++ "=" ++ show v)) (inspect program)

-- Preserve the same batch schedule and checkpoint path as normal training.
-- Each measured block reports aggregate times, with no per-step logging.
profileBlock load s buffers indices = do
    let measure (acc,totals) i = do
            a <- now
            load i
            b <- now
            unless (a >= 0 && b >= a) (error "invalid gather clock")
            (loss,times) <- fmap require (profileBuffers now s buffers)
            let sample = ("gather",b-a):times
                add (k,u) (_,v) = (k,u+v)
                sums = if null totals then sample else zipWith add totals sample
                total = acc + realToFrac loss :: Double
            total `seq` sum (map snd sums) `seq` return (total,sums)
    foldM measure (0,[]) indices

train profile name batch cfg corpus output resume target seed info x y = do
    let [v,split,batches,hash] = info
        vocab = fromIntegral v
        count = batch * contextLength cfg
        (fields,program) = setup batch cfg
        load i = S.withPtr x count $ \px -> S.withPtr y (count*vocab) $ \py -> do
            ok <- gather corpus i (fromIntegral seed) px py
            unless (ok == 1) (error "LM batch bounds")
    alphabet <- mapM (codepoint corpus) [0..v-1]
    let tag = checkpointTag name cfg seed info alphabet
    report ("vocab=" ++ show v ++ " train_chars=" ++ show split ++
            " val_tokens=" ++ show (batches*fromIntegral count) ++ " seed=" ++ show seed ++
            " corpus_id=" ++ show hash)
    when profile $ do
        report ("preset=" ++ name ++ " batch=" ++ show batch ++ " context=" ++ show (contextLength cfg) ++
                " dim=" ++ show (modelDim cfg) ++ " hidden=" ++ show (hiddenDim cfg) ++
                " layers=" ++ show (layerCount cfg))
        describe program
    result <- withSession program (require (initialize cfg seed)) $ \s -> do
        start <- case resume of
            Nothing -> return 0
            Just file -> do
                n <- fmap require (restoreCheckpoint s file tag)
                unless (n < target) (error "target must exceed restored step")
                report ("restored_step=" ++ show n)
                return n
        when (profile && target-start <= 50) (error "profile requires more than 50 updates")
        let buffers = [("tokens",x),("labels",y)]
            evaluate = validate batch cfg fields s load batches x y
            update acc i = do
                load i
                loss <- stepBuffers s buffers
                let total = acc + realToFrac (require loss) :: Double
                total `seq` return total
            loop n = do
                let limit = if profile && n-start < 50 then start+50 else target
                    steps = min (50 - n `mod` 50) (limit-n)
                    end = n+steps
                begin <- now
                (total,times) <- if profile && n-start >= 50
                    then profileBlock load s buffers [n..end-1]
                    else do
                        loss <- foldM update 0 [n..end-1]
                        return (loss,[])
                finish <- now
                unless (begin >= 0 && finish > begin) (error "invalid training clock")
                let seconds = fromIntegral (finish-begin)/1e9 :: Double
                    rate = fromIntegral steps*fromIntegral count/seconds
                report ("step=" ++ show end ++ " train_loss=" ++ show (total/fromIntegral steps)
                        ++ " tokens_s=" ++ show rate ++ " train_ns=" ++ show (finish-begin))
                unless (null times) $ report ("profile_steps=" ++ show steps ++
                    concat [" " ++ k ++ "_ns=" ++ show ns | (k,ns) <- times])
                when (end == target || end `mod` 100 == 0) $ do
                    evaluate end
                    saved <- saveCheckpoint s output tag
                    unless (require saved == end) (error "checkpoint step mismatch")
                    report ("saved_step=" ++ show end)
                when (end < target) (loop end)
        evaluate start
        loop start
    require result `seq` return ()

usage = "usage: train-lm [--profile] CORPUS STEPS --save FILE [--resume FILE] [--seed N] [--preset tiny|wide|deep|long|batch|scale]"
number s = case reads s :: [(Integer,String)] of
    [(i,"")] | i >= 0 && i <= 2147483646 -> fromInteger i
    _ -> error usage

options dst src seed preset [] = case dst of
    Just file | not (null file) -> (file,src,maybe 42 id seed,maybe "tiny" id preset)
    _ -> error usage
options Nothing src seed p ("--save":file:rest) = options (Just file) src seed p rest
options dst Nothing seed p ("--resume":file:rest) = options dst (Just file) seed p rest
options dst src Nothing p ("--seed":n:rest) = options dst src (Just (number n)) p rest
options dst src seed Nothing ("--preset":p:rest) = options dst src seed (Just p) rest
options _ _ _ _ _ = error usage

main :: IO ()
main = do
    argv <- getArgs
    let (profile,args) = case argv of
            "--profile":rest -> (True,rest)
            _ -> (False,argv)
    case args of
        path:steps:rest | number steps > (0::Int64) -> do
            let (output,resume,seed,name) = options Nothing Nothing Nothing Nothing rest
                (batch,base) = maybe (error usage) id (lookup name (presets 0))
                width = contextLength base
                count = batch*width
            withCString path $ \src -> withCString output $ \dst -> allocaArray 4 $ \meta ->
                bracket (openCorpus src dst (fromIntegral batch) (fromIntegral width) meta) closeCorpus $ \corpus -> do
                    unless (corpus /= nullPtr)
                        (error ("expected UTF-8 corpus with >=" ++ show (10*(count+1)) ++ " characters, >=2 symbols and distinct output"))
                    info <- peekArray 4 meta
                    let vocab = fromIntegral (head info)
                        cfg = base { vocabSize = vocab }
                    S.withBuffer count $ \x -> S.withBuffer (count*vocab) $ \y ->
                        train profile name batch cfg corpus output resume (number steps) seed info x y
        _ -> error usage
