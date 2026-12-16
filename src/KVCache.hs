module KVCache (Decoder, withDecoder, withDecoderCache, decode, reset, position, cacheBytes, PlanStats(..), planStats) where
import Tensor
import Llama
import NN
import Attention
import qualified StorageCPU as S
import Control.Concurrent.MVar
import Control.Exception (bracket)
import Control.Monad (unless)
import Data.IORef
import Foreign.Marshal.Array (copyArray, advancePtr)

data PlanStats = PlanStats { planCompileCount :: !Int, planExecuteCount :: !Int, attentionCacheHits :: !Int, attentionCacheMisses :: !Int, cachedPositions :: !Int } deriving (Show, Eq)
data LayerPlan = LayerPlan S.Plan S.Plan
data Decoder = Decoder Config [(StorageId,S.Buffer)] [(S.Buffer,S.Buffer)] S.Buffer S.Buffer [LayerPlan] S.Plan (Int -> Int -> Graph Tensor) Int (IORef [(Int,[S.Plan])]) (IORef PlanStats) (MVar (Maybe Int))

cacheBytes :: Config -> Integer
cacheBytes c = 8 * toInteger (layerCount c) * toInteger (contextLength c) * toInteger (kvHeads c) * toInteger (modelDim c `div` queryHeads c)

compileTracked :: IORef PlanStats -> Graph Tensor -> IO S.Plan
compileTracked stats g = case S.compile g of
    Left e -> error e
    Right p -> S.forcePlan p `seq` do
        modifyIORef stats (\s -> s {planCompileCount = planCompileCount s + 1})
        return p

withDecoder :: Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDecoder = withDecoderCache 0

-- Capacity is in prefix shapes, not tokens or bytes. Zero disables attention caching.
withDecoderCache :: Int -> Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDecoderCache capacity c wg bs action = do
    case runStorageGraph (validateConfig c >> scalar 0) of
        Left e -> error e
        Right _ -> return ()
    unless (capacity >= 0) (error "negative plan cache capacity")
    let sh = [contextLength c,j,d]
    unless (validShape sh && maximum (0:map fst bs) <= maxBound-5) (error "cache shape or slot overflow")
    stats <- newIORef (PlanStats 0 0 0 0 0)
    cache <- newIORef []
    plans <- mapM (\i -> do
        k <- compileTracked stats (project i True)
        v <- compileTracked stats (project i False)
        return (LayerPlan k v)) [0..layerCount c-1]
    final <- compileTracked stats $ do
        w <- wg
        a <- external [1,m] key
        rmsnorm (normEps c) (finalNorm w) a >>= linear (outputWeight w)
    alloc (layerCount c) (numel sh) [] $ \cs ->
        S.withBuffer (d `div` 2) $ \cosBuf -> S.withBuffer (d `div` 2) $ \sinBuf ->
        bracket (newMVar (Just 0)) (\v -> modifyMVar_ v (\_ -> writeIORef cache [] >> return Nothing)) $ \state ->
            action (Decoder c bs cs cosBuf sinBuf plans final attentionGraph capacity cache stats state)
  where
    m = modelDim c; h = queryHeads c; j = kvHeads c; d = m `div` h
    key = 1 + maximum (0:map fst bs)
    rotate z = do
        co <- external [1,1,d `div` 2,1] (key+3)
        si <- external [1,1,d `div` 2,1] (key+4)
        ropeWith co si z
    project i isKey = do
        w <- wg
        let l = layers w !! i
        a <- external [1,m] key >>= rmsnorm (normEps c) (attNorm l)
        z <- linear (if isKey then wk l else wv l) a >>= reshape [1,j,d]
        if isKey then rotate z else return z
    attentionGraph pos i = do
        w <- wg
        let l = layers w !! i
        a <- external [1,m] key
        q <- rmsnorm (normEps c) (attNorm l) a >>= linear (wq l) >>= reshape [1,h,d] >>= rotate
        k <- external [pos+1,j,d] (key+1)
        v <- external [pos+1,j,d] (key+2)
        z <- attention pos q k v >>= reshape [1,m] >>= linear (wo l)
        r <- add a z
        f <- rmsnorm (normEps c) (ffnNorm l) r >>= swiglu (w1 l) (w2 l) (w3 l)
        add r f
    alloc 0 _ acc k = k (reverse acc)
    alloc n size acc k = S.withBuffer size $ \a -> S.withBuffer size $ \b -> alloc (n-1) size ((a,b):acc) k

position :: Decoder -> IO Int
position (Decoder _ _ _ _ _ _ _ _ _ _ _ state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just n -> return n

reset :: Decoder -> IO ()
reset (Decoder _ _ _ _ _ _ _ _ _ _ _ state) = modifyMVar_ state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> return (Just 0)

planStats :: Decoder -> IO PlanStats
planStats (Decoder _ _ _ _ _ _ _ _ _ _ stats state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> readIORef stats

-- One token per call; retry overwrites the same cache row in every layer.
decode :: Decoder -> Int -> IO [Float]
decode (Decoder c bs caches cosBuf sinBuf plans final graph capacity cache stats state) token = modifyMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just pos -> do
        unless (pos < contextLength c && token >= 0 && token < vocabSize c) (error "invalid decode position or token")
        e <- case lookup 0 bs of Nothing -> error "missing embedding"; Just b -> return b
        let angles = [fromIntegral pos / ropeBase c ** (fromIntegral (2*i) / fromIntegral d) | i <- [0..d `div` 2-1]]
        S.writeBuffer cosBuf (map cos angles)
        S.writeBuffer sinBuf (map sin angles)
        aps <- attentionPlans pos
        logits <- S.gatherRows e (vocabSize c) m [token] $ \x -> go pos caches plans aps x
        return (Just (pos+1),logits)
  where
    m = modelDim c; h = queryHeads c; j = kvHeads c; d = m `div` h; width = j*d
    key = 1 + maximum (0:map fst bs)
    rotary = [(key+3,cosBuf),(key+4,sinBuf)]
    attentionPlans pos = do
        entries <- readIORef cache
        ps <- case lookup pos entries of
            Just ps -> do
                modifyIORef stats (\s -> s {attentionCacheHits = attentionCacheHits s + 1})
                return ps
            Nothing -> do
                ps <- mapM (\i -> compileTracked stats (graph pos i)) [0..layerCount c-1]
                modifyIORef stats (\s -> s {attentionCacheMisses = attentionCacheMisses s + 1})
                return ps
        let next = take capacity ((pos,ps):filter ((/=pos) . fst) entries)
        length next `seq` writeIORef cache next
        modifyIORef stats (\s -> s {cachedPositions = length next})
        return ps
    run plan bindings action = do
        result <- S.withBorrowedBindings plan bindings action
        modifyIORef stats (\s -> s {planExecuteCount = planExecuteCount s + 1})
        return result
    go _ [] [] [] x = run final ((key,x):bs) S.runSession
    go pos ((kc,vc):rest) (LayerPlan kp vp:ls) (ap:as) x = S.withBuffer width $ \kt -> S.withBuffer width $ \vt -> do
        run kp ((key,x):rotary++bs) (\s -> S.runInto s kt)
        run vp ((key,x):bs) (\s -> S.runInto s vt)
        append pos kc kt
        append pos vc vt
        S.withBuffer m $ \y -> do
            run ap ((key,x):(key+1,kc):(key+2,vc):rotary++bs) (\s -> S.runInto s y)
            go pos rest ls as y
    go _ _ _ _ _ = error "decoder plan layout mismatch"
    append pos dst src = S.withPtr src width $ \a -> S.withPtr dst ((pos+1)*width) $ \b -> copyArray (advancePtr b (pos*width)) a width
