module KVCache (Decoder, withDecoder, withDynamicDecoder, withMultiDecoder, withDecoderCache, decode, decodeGreedy, decodeSample, decodeForward, prefillToken, reset, position, cacheBytes, PlanStats(..), planStats, SessionStats(..), sessionStats) where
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
import Sampler (Sampling(..))

data PlanStats = PlanStats { planCompileCount :: !Int, planExecuteCount :: !Int, attentionCacheHits :: !Int, attentionCacheMisses :: !Int, cachedPositions :: !Int } deriving (Show, Eq)
data SessionStats = SessionStats { persistentSessions :: !Int, transientSessions :: !Int, persistentExecutions :: !Int } deriving (Show, Eq)
data LayerPlan = LayerPlan S.PersistentSession S.PersistentSession | MultiLayer S.PersistentSession S.Buffer
data Decoder = Decoder Config [(StorageId,S.Buffer)] [(S.Buffer,S.Buffer)] S.Buffer S.Buffer [LayerPlan] S.PersistentSession S.Buffer S.Buffer S.Buffer S.Buffer (Maybe (S.Buffer,[S.PersistentSession])) (Int -> Int -> Graph Tensor) Int (IORef SessionStats) (IORef [(Int,[S.Plan])]) (IORef PlanStats) (MVar (Maybe Int))

cacheBytes :: Config -> Integer
cacheBytes c = 8 * toInteger (layerCount c) * toInteger (contextLength c) * toInteger (kvHeads c) * toInteger (modelDim c `div` queryHeads c)

compileTracked :: IORef PlanStats -> Graph Tensor -> IO S.Plan
compileTracked stats g = case S.compile g of
    Left e -> error e
    Right p -> S.forcePlan p `seq` do
        modifyIORef stats (\s -> s {planCompileCount = planCompileCount s + 1})
        return p

withDecoder :: Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDecoder = withMultiDecoder

withDynamicDecoder :: Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDynamicDecoder = withDecoderMode False True 0

withMultiDecoder :: Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withMultiDecoder = withDecoderMode True True 0

-- Capacity is in prefix shapes, not tokens or bytes. Zero disables attention caching.
withDecoderCache :: Int -> Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDecoderCache = withDecoderMode False False

withDecoderMode multi dynamic capacity c wg bs action = do
    case runStorageGraph (validateConfig c >> scalar 0) of
        Left e -> error e
        Right _ -> return ()
    unless (capacity >= 0) (error "negative plan cache capacity")
    let sh = [contextLength c,j,d]
    unless (validShape sh && maximum (0:map fst bs) <= maxBound-7) (error "cache shape or slot overflow")
    unless (not dynamic || contextLength c <= 16777216) (error "dynamic context exceeds exact scalar range")
    stats <- newIORef (PlanStats 0 0 0 0 0)
    cache <- newIORef []
    ss <- newIORef (SessionStats ((if multi then 2 else if dynamic then 3 else 2)*layerCount c+1) 0 0)
    plans <- if multi then return [] else mapM (\i -> do
        k <- compileTracked stats (project i True)
        v <- compileTracked stats (project i False)
        return (k,v)) [0..layerCount c-1]
    final <- compileTracked stats $ do
        w <- wg
        a <- external [1,m] key
        rmsnorm (normEps c) (finalNorm w) a >>= linear (outputWeight w)
    alloc (layerCount c) (numel sh) [] $ \cs ->
        S.withBuffer (d `div` 2) $ \cosBuf -> S.withBuffer (d `div` 2) $ \sinBuf ->
        S.withBuffer m $ \x -> S.withBuffer m $ \y ->
        S.withBuffer (j*d) $ \kt -> S.withBuffer (j*d) $ \vt ->
        let rotary = [(key+3,cosBuf),(key+4,sinBuf)] in
        S.withBuffer m $ \qt ->
        prepareProjection stats qt plans ((key,x):rotary++bs) ((key,x):bs) $ \sessions ->
        S.withPersistentBindings final ((key,x):bs) $ \finalSession ->
        prepareDynamic stats cs ((key+6,qt):(key,x):rotary++bs) $ \dyn ->
        bracket (newMVar (Just 0)) (\v -> modifyMVar_ v (\_ -> writeIORef cache [] >> return Nothing)) $ \state ->
            action (Decoder c bs cs cosBuf sinBuf sessions finalSession x y kt vt dyn attentionGraph capacity ss cache stats state)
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
    attentionGraph pos i = attentionGraphMode False pos i
    attentionGraphMode dyn pos i = do
        w <- wg
        let l = layers w !! i
        a <- external [1,m] key
        q <- if multi then external [1,h,d] (key+6) else rmsnorm (normEps c) (attNorm l) a >>= linear (wq l) >>= reshape [1,h,d] >>= rotate
        k <- external [pos+1,j,d] (key+1)
        v <- external [pos+1,j,d] (key+2)
        att <- if dyn then external [] (key+5) >>= \n -> dynamicAttention n q k v else attention pos q k v
        z <- reshape [1,m] att >>= linear (wo l)
        r <- add a z
        f <- rmsnorm (normEps c) (ffnNorm l) r >>= swiglu (w1 l) (w2 l) (w3 l)
        add r f
    projectMany i = do
        w <- wg
        let l = layers w !! i
        a <- external [1,m] key >>= rmsnorm (normEps c) (attNorm l)
        q <- linear (wq l) a >>= reshape [1,h,d] >>= rotate
        k <- linear (wk l) a >>= reshape [1,j,d] >>= rotate
        v <- linear (wv l) a >>= reshape [1,j,d]
        return [q,k,v]
    prepareProjection stats qt plans kb vb k
        | not multi = prepareLayers plans kb vb [] k
        | otherwise = loop 0 []
      where
        loop i acc | i == layerCount c = k (reverse acc)
        loop i acc = case S.compileMany (projectMany i) of
            Left e -> error e
            Right p -> S.forcePlan p `seq` do
                modifyIORef stats (\s -> s {planCompileCount = planCompileCount s + 1})
                S.withPersistentBindings p kb $ \session -> loop (i+1) (MultiLayer session qt:acc)
    prepareDynamic stats cs bindings k
        | not dynamic = k Nothing
        | otherwise = S.withBuffer 1 $ \extent ->
            let loop _ [] acc = k (Just (extent,reverse acc))
                loop i ((kc,vc):rest) acc = do
                    p <- compileTracked stats (attentionGraphMode True (contextLength c-1) i)
                    S.withPersistentBindings p ((key+5,extent):(key+1,kc):(key+2,vc):bindings) $ \session ->
                        loop (i+1) rest (session:acc)
            in loop 0 cs []
    prepareLayers [] _ _ acc k = k (reverse acc)
    prepareLayers ((kp,vp):rest) kb vb acc k =
        S.withPersistentBindings kp kb $ \ks -> S.withPersistentBindings vp vb $ \vs ->
            prepareLayers rest kb vb (LayerPlan ks vs:acc) k
    alloc 0 _ acc k = k (reverse acc)
    alloc n size acc k = S.withBuffer size $ \a -> S.withBuffer size $ \b -> alloc (n-1) size ((a,b):acc) k

position :: Decoder -> IO Int
position (Decoder _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just n -> return n

reset :: Decoder -> IO ()
reset (Decoder _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ state) = modifyMVar_ state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> return (Just 0)

planStats :: Decoder -> IO PlanStats
planStats (Decoder _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ _ stats state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> readIORef stats

sessionStats :: Decoder -> IO SessionStats
sessionStats (Decoder _ _ _ _ _ _ _ _ _ _ _ _ _ _ ss _ _ state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> readIORef ss

-- One token per call; retry overwrites the same cache row in every layer.
decode :: Decoder -> Int -> IO [Float]
decode = decodeWith (\s run -> run (S.runPersistent s))

decodeGreedy :: Decoder -> Int -> IO Int
decodeGreedy = decodeWith (\s run -> run (S.runPersistentResult s S.nativeArgmax))

decodeForward :: Decoder -> Int -> IO ()
decodeForward = decodeWith (\s run -> run (S.runPersistentResult s (\_ _ -> return ())))

decodeSample :: Decoder -> Sampling -> Integer -> Int -> IO (Int,Integer)
decodeSample d (Sampling temp k p) seed = decodeWith (\s run -> run (S.runPersistentResult s (\ptr n -> S.nativeSample ptr n temp k p seed))) d

prefillToken :: Decoder -> Int -> IO ()
prefillToken = decodeWith (\_ _ -> return ())

decodeWith :: (S.PersistentSession -> (IO a -> IO a) -> IO a) -> Decoder -> Int -> IO a
decodeWith finish (Decoder c bs caches cosBuf sinBuf plans final x y kt vt dyn graph capacity ss cache stats state) token = modifyMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just pos -> do
        unless (pos < contextLength c && token >= 0 && token < vocabSize c) (error "invalid decode position or token")
        e <- case lookup 0 bs of Nothing -> error "missing embedding"; Just b -> return b
        let angles = [fromIntegral pos / ropeBase c ** (fromIntegral (2*i) / fromIntegral d) | i <- [0..d `div` 2-1]]
        S.writeBuffer cosBuf (map cos angles)
        S.writeBuffer sinBuf (map sin angles)
        aps <- case dyn of
            Nothing -> map Left <$> attentionPlans pos
            Just (extent,sessions) -> do
                S.writeBuffer extent [fromIntegral (pos+1)]
                return (map Right sessions)
        S.withPtr e (vocabSize c*m) $ \src -> S.withPtr x m $ \dst -> copyArray dst (advancePtr src (token*m)) m
        logits <- go pos caches plans aps x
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
        modifyIORef ss (\s -> s {transientSessions = transientSessions s + 1})
        modifyIORef stats (\s -> s {planExecuteCount = planExecuteCount s + 1})
        return result
    counted action = do
        result <- action
        modifyIORef ss (\s -> s {persistentExecutions = persistentExecutions s + 1})
        modifyIORef stats (\s -> s {planExecuteCount = planExecuteCount s + 1})
        return result
    go _ [] [] [] _ = finish final counted
    go pos ((kc,vc):rest) (lp:ls) (ap:as) x = do
        case lp of
            LayerPlan kp vp -> do
                counted (S.runPersistentInto kp kt)
                counted (S.runPersistentInto vp vt)
            MultiLayer qp qt -> counted (S.runPersistentManyInto qp [qt,kt,vt])
        append pos kc kt
        append pos vc vt
        case ap of
            Left p -> run p ((key,x):(key+1,kc):(key+2,vc):rotary++bs) (\s -> S.runInto s y)
            Right session -> counted (S.runPersistentInto session y)
        S.withPtr y m $ \src -> S.withPtr x m $ \dst -> copyArray dst src m
        go pos rest ls as x
    go _ _ _ _ _ = error "decoder plan layout mismatch"
    append pos dst src = S.withPtr src width $ \a -> S.withPtr dst ((pos+1)*width) $ \b -> copyArray (advancePtr b (pos*width)) a width
