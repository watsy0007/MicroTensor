{-# LANGUAGE ForeignFunctionInterface #-}
-- | Metal transformer session and execution-plan integration.
module Backend.TransformerMetal (withMetalSession, withMetalSessionKernels, P, B) where
import GGUF.Architecture
import GGUF.Mapped
import GGUF.Model (lookupTensor)
import GGUF.Storage
import GGUF.Weight (openWeightView, planProjection)
import Compiler.Weights (linearDimensions, linearWeight, weightLayout)
import GGUF.Tensor (GGMLType(..))
import Model.Transformer
import Model.FFNExpression (FFNOps(..), expressFFN)
import Model.AttentionPlan (prepareAttentionPlan, runAttentionPlan)
import Runtime.Session
import Runtime.Backend (withPrepared)
import Control.Exception (bracket)
import Control.Monad (unless, forM_, when)
import System.IO (hPutStrLn, stderr)
import Data.IORef
import System.Environment (lookupEnv)
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.C.Types
import Foreign.Marshal.Utils (copyBytes)

data Context
data Plan
data Buffer
type B = Ptr Buffer
type P = Ptr Plan
data Weight = Weight StorageView B CSize
foreign import ccall "mt_metal_buffer_file" fileBuffer :: Ptr Context -> CInt -> CSize -> IO B
foreign import ccall "mt_plan_enable_ffn" enableFFN :: P -> IO CInt
foreign import ccall "mt_plan_project8" project8 :: P -> B -> CSize -> B -> B -> CUInt -> CUInt -> CUInt -> IO CInt
foreign import ccall "mt_plan_matvec_at" matvecAt :: P -> B -> CSize -> B -> B -> CUInt -> CUInt -> CUInt -> IO CInt
foreign import ccall "mt_plan_copy_at" copyAt :: P -> B -> CSize -> B -> CSize -> CSize -> IO CInt
foreign import ccall "mt_metal_create" create :: IO (Ptr Context)
foreign import ccall "mt_metal_destroy" destroy :: Ptr Context -> IO ()
foreign import ccall "mt_metal_buffer_alloc" alloc :: Ptr Context -> CSize -> IO B
foreign import ccall "mt_metal_buffer_free" release :: B -> IO ()
foreign import ccall "mt_metal_buffer_data" ptr :: B -> IO (Ptr Word8)
foreign import ccall "mt_plan_create" planCreate :: Ptr Context -> IO P
foreign import ccall "mt_plan_free" planFree :: P -> IO ()
foreign import ccall "mt_plan_profile" profileField :: P -> CUInt -> IO Int64
foreign import ccall "mt_plan_begin" begin :: P -> IO CInt
foreign import ccall "mt_plan_end" end :: P -> IO CInt
foreign import ccall "mt_plan_abort" abort :: P -> IO ()
foreign import ccall "mt_plan_copy" blit :: P -> B -> B -> CSize -> CSize -> IO CInt
foreign import ccall "mt_plan_op" op :: P -> CUInt -> B -> B -> B -> CUInt -> CUInt -> CUInt -> CFloat -> IO CInt
foreign import ccall "mt_plan_attention" attention :: P -> B -> B -> B -> B -> B -> CUInt -> CUInt -> CUInt -> CUInt -> IO CInt
foreign import ccall "mt_q8_dequant" dequant :: Ptr Word8 -> Int64 -> Ptr Float -> Int64 -> IO CInt

bad :: String -> IO a
bad = ioError . userError
checked :: String -> IO (Ptr a) -> IO (Ptr a)
checked name f = do
    p <- f
    if p == nullPtr then bad name else return p
ok :: String -> IO CInt -> IO ()
ok name f = do
    rc <- f
    unless (rc == 0) (bad (name ++ " failed: " ++ show rc))

withMetalSession :: MappedModel -> Integer -> (Integer -> Ptr Float -> IO ()) -> (DecoderSession -> IO a) -> IO a
withMetalSession = withMetalSessionKernels (\_ _ _ _ _ native -> return native)

withMetalSessionKernels select m cap emit action = do
    let desc = mappedDescriptor m
        tied = case lookupTensor "output.weight" desc of Nothing -> True; Just _ -> False
    s <- readSpec desc
    unless (null (validateWeights desc (expectedWeights s tied))) (bad "invalid model schema")
    unless (cap > 0 && cap <= context s) (bad "invalid capacity")
    let d = embeddingDim s; f = feedForwardDim s; k = headDim s
        h = heads s; kh = kvHeads s; q = h*k; v = kh*k; n = vocabulary s
    unless (all (\z -> z > 0 && z <= 4294967295) [d,f,k,h,kh,q,v,n,cap]) (bad "Metal dimension overflow")
    bracket (checked "Metal context" create) destroy $ \ctx ->
      bracket (checked "Metal plan" (planCreate ctx)) planFree $ \p ->
       bracket (newIORef []) (\r -> readIORef r >>= mapM_ release) $ \arena -> do
        (shared, base) <- withMappingFile m $ \fd size src -> do
            b <- fileBuffer ctx fd (fromIntegral size)
            unless (b == nullPtr) (writeIORef arena [b])
            return (b, src)
        hPutStrLn stderr (if shared == nullPtr then "metal_weights=copy" else "metal_weights=mapped")
        let bytes z = do
                unless (z > 0 && z <= toInteger (maxBound :: Int)) (bad "buffer size overflow")
                b <- checked "Metal buffer" (alloc ctx (fromInteger z))
                old <- readIORef arena
                writeIORef arena (b:old)
                return b
            buf z = bytes (4*z)
            resolve name = do
                view <- openWeightView m name
                withStorageBytes view $ \size src -> do
                    let off = src `minusPtr` base
                    if shared /= nullPtr && off >= 0 && off `mod` 4 == 0 then
                        return (Weight view shared (fromIntegral off))
                    else do
                        dst <- bytes size
                        dp <- ptr dst
                        copyBytes dp src (fromInteger size)
                        return (Weight view dst 0)
            prepare plan bind use = mapM (prepareLayer bind) (planLayers plan) >>= use
        emb <- resolve "token_embd.weight"
        out <- if tied then return emb else resolve "output.weight"
        norm <- resolve "output_norm.weight"
        withPrepared prepare (transformerPlan s tied) resolve $ \layers -> do
          x <- buf d; z <- buf d; w <- buf (max d k)
          vb <- buf v; ab <- buf q; qb <- buf q; kb <- buf v
          y <- buf d; g <- buf f; u <- buf f; logits <- buf n
          flag <- lookupEnv "MT_METAL_FFN_BATCH"
          unless (flag `elem` [Nothing,Just "0",Just "1"]) (bad "invalid MT_METAL_FFN_BATCH")
          let useBatch = flag == Just "1"
          when useBatch $ do
              unless (8*max d f <= 2147483647) (bad "FFN batch overflow")
              ok "FFN pipeline" (enableFFN p)
              hPutStrLn stderr "metal_ffn_batch=8"
          tmp <- buf (max (if useBatch then 8*d else d) q); scores <- buf (h*cap)
          caches <- mapM (\_ -> do a <- buf (cap*v); b <- buf (cap*v); return (a,b)) [1..blocks s]
          schedule <- fmap (maybe "chunk" id) (lookupEnv "MT_METAL_PREFILL")
          unless (schedule `elem` ["token", "chunk"]) (bad "invalid MT_METAL_PREFILL")
          when (useBatch && schedule /= "chunk") (bad "batched FFN requires chunk schedule")
          staging <- if schedule == "chunk" then mapM (\_ -> buf d) [1..8 :: Integer] else return []
          slot <- newIORef Nothing
          let cp count src dst = ok "copy" (blit p src dst 0 (fromInteger (count*4)))
              apply kind rows cols pos param a b dst = ok "elementwise" (op p kind a b dst (fromInteger rows) (fromInteger cols) (fromInteger pos) (realToFrac param))
              inplace kind rows cols pos param a b =
                  if kind == 0 then do
                      apply kind rows cols pos param a b tmp
                      cp (rows*cols) tmp a
                  else apply kind rows cols pos param a b a
              embed (Weight view _ _) token dst = withRowBytes view token $ \size src -> do
                  selected <- readIORef slot
                  let target = maybe dst id selected
                  dp <- ptr target
                  case storageType (viewLayout view) of
                      F32 -> copyBytes dp src (fromInteger size)
                      Q8_0 -> ok "embedding" (dequant src (fromInteger size) (castPtr dp) (fromInteger d))
                      _ -> bad "unsupported embedding"
                  case selected of
                      Nothing -> return ()
                      Just b -> cp d b dst
              readWeight (Weight view b off) dst = ok "weight copy" (copyAt p b off dst 0 (fromInteger (rowWidth (viewLayout view)*4)))
              project (Weight view b off) src dst = do
                  let l = viewLayout view
                      variant = if storageType l == Q8_0 then 2 else 0
                  ok "matvec" (matvecAt p b off src dst (fromInteger (rowCount l)) (fromInteger (rowWidth l)) variant)
              attend i pos qbuf kbuf vbuf dst = do
                  let (kc,vc) = caches !! fromInteger i
                      offset = fromInteger (pos*v*4)
                      count = fromInteger (v*4)
                  ok "append K" (blit p kbuf kc offset count)
                  ok "append V" (blit p vbuf vc offset count)
                  ok "attention" (attention p qbuf kc vc scores dst (fromInteger h) (fromInteger kh) (fromInteger k) (fromInteger (pos+1)))
              native = ( (\count a b -> inplace 3 1 count 0 0 b a)
                       , (\count eps a b -> inplace 0 1 count 0 eps b a)
                       , (\width rows eps a b -> inplace 0 rows width 0 eps b a)
                       , (\count a b -> inplace 2 1 count 0 0 a b))
          let scratch count = buf (if useBatch && count > 1 then max count (8*max d f) else count)
          (addK,rmsK,headK,gateK) <- select s p scratch ptr cp native
          let ops = TransformerOps embed readWeight cp addK rmsK headK
                  (\spec pos rows b -> inplace (if architecture spec == Qwen3 then 1 else 4) rows (headDim spec) pos (ropeTheta spec) b b)
                  attend gateK
                  (\_ _ -> return ()) (\_ _ _ -> project) (\_ -> project)
                  (\_ _ _ -> return ())
              buffers = TransformerBuffers x z w vb ab qb kb y g u logits
          (start,steps,finish) <- prepareTransformerPhases s layers emb norm out ops buffers
          let forward want pos token = do
                  start pos token
                  forM_ steps ($ pos)
                  when want (finish pos)
              prepare8 (Weight view b off) = do
                  linear <- either bad return (planProjection 8 view)
                  let (_,width,outputs) = linearDimensions linear
                      variant = if storageType (weightLayout (linearWeight linear)) == Q8_0 then 2 else 0
                  return (\src dst -> ok "FFN project8"
                      (project8 p b off src dst (fromIntegral outputs) (fromIntegral width) variant))
              bindAttention (i,views) = case prepareAttentionPlan s i views ops buffers of
                  Left err -> bad err
                  Right plan -> do
                      gateP <- prepare8 (ffnGate views)
                      upP <- prepare8 (ffnUp views)
                      downP <- prepare8 (ffnDown views)
                      return (ffnNorm views,gateP,upP,downP,plan)
          full <- if not useBatch then return (\_ _ _ -> bad "FFN batch disabled") else do
              plans <- mapM bindAttention layers
              hidden <- buf (8*d); normalized <- buf (8*d)
              gates <- buf (8*f); ups <- buf (8*f); down <- buf (8*d)
              let row src i dst j = ok "FFN row" (copyAt p src (fromInteger (i*d*4)) dst (fromInteger (j*d*4)) (fromInteger (d*4)))
                  normalize8 weight input = do
                      readWeight weight w
                      cp (8*d) input normalized
                      headK d 8 (epsilon s) w normalized
                      return normalized
                  projectBatch (run,dst) input = run input dst >> return dst
                  activate8 a b = gateK (8*f) a b >> return a
                  residual8 input output = addK (8*d) output input >> return input
                  algebra = FFNOps normalize8 projectBatch activate8 residual8
              return $ \pos ts want -> do
                  writeIORef slot Nothing
                  forM_ (zip3 [0..] ts staging) $ \(i,t,b) -> do
                      embed emb t b
                      row b 0 hidden i
                  forM_ plans $ \(normW,gateP,upP,downP,plan) -> do
                      forM_ [0..7] $ \i -> do
                          row hidden i x 0
                          runAttentionPlan plan (pos+i)
                          row x 0 hidden i
                      _ <- expressFFN algebra normW (gateP,gates)
                          (upP,ups) (downP,down) hidden
                      return ()
                  when want $ do
                      row hidden 7 x 0
                      finish (pos+7)
          let step wantLogits pos token = bracket (ok "begin" (begin p)) (\_ -> abort p) $ \_ -> do
                  forward wantLogits pos token
                  ok "end" (end p)
                  when wantLogits $ do
                      lp <- ptr logits
                      emit n (castPtr lp)
              batch mode pos tokens
                  | schedule /= "chunk" || mode == AllLogits = selectiveBatch step mode pos tokens
                  | otherwise = chunks pos tokens
              chunks _ [] = return ()
              chunks pos tokens = do
                  let (ts,rest) = splitAt 8 tokens
                      lastChunk = null rest
                      count = length ts
                  bracket (ok "begin chunk" (begin p)) (\_ -> abort p >> writeIORef slot Nothing) $ \_ -> do
                      if useBatch && count == 8 then full pos ts lastChunk else
                          forM_ (zip (zip [0..] ts) staging) $ \((i,t),b) -> do
                              writeIORef slot (Just b)
                              forward (lastChunk && i == count-1) (pos + toInteger i) t
                      ok "end chunk" (end p)
                      when lastChunk $ do
                          lp <- ptr logits
                          emit n (castPtr lp)
                  chunks (pos + toInteger count) rest
          enabled <- lookupEnv "MT_METAL_PROFILE"
          let names = ["command_buffers","compute_encoders","blit_encoders","dispatches","barriers","encode_ns","submit_wait_ns","gpu_ns"]
              snapshot = if enabled /= Just "1" then return [] else do
                  values <- mapM (profileField p) [0..7]
                  unless (all (>=0) values) (bad "Metal profile unavailable")
                  return [("metal_"++name,toInteger value) | (name,value) <- zip names values]
          withBatchDecoderState cap n (step True) batch snapshot action
