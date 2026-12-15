module KVCache (Decoder, withDecoder, decode, reset, position, cacheBytes) where
import Tensor
import Llama
import NN
import Attention
import qualified StorageCPU as S
import Control.Concurrent.MVar
import Control.Exception (bracket)
import Control.Monad (unless)
import Foreign.Marshal.Array (copyArray, advancePtr)

data Decoder = Decoder Config (Graph ModelWeights) [(StorageId,S.Buffer)] [(S.Buffer,S.Buffer)] (MVar (Maybe Int))

cacheBytes :: Config -> Integer
cacheBytes c = 8 * toInteger (layerCount c) * toInteger (contextLength c) * toInteger (kvHeads c) * toInteger (modelDim c `div` queryHeads c)

withDecoder :: Config -> Graph ModelWeights -> [(StorageId,S.Buffer)] -> (Decoder -> IO a) -> IO a
withDecoder c wg bs action = do
    case runStorageGraph (validateConfig c >> scalar 0) of
        Left e -> error e
        Right _ -> return ()
    let sh = [contextLength c,kvHeads c,modelDim c `div` queryHeads c]
    unless (validShape sh) (error "cache shape overflow")
    alloc (layerCount c) (numel sh) [] $ \cs ->
        bracket (newMVar (Just 0)) (\v -> modifyMVar_ v (\_ -> return Nothing)) (action . Decoder c wg bs cs)
  where
    alloc 0 _ acc k = k (reverse acc)
    alloc n size acc k = S.withBuffer size $ \a -> S.withBuffer size $ \b -> alloc (n-1) size ((a,b):acc) k

position :: Decoder -> IO Int
position (Decoder _ _ _ _ state) = withMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just n -> return n

reset :: Decoder -> IO ()
reset (Decoder _ _ _ _ state) = modifyMVar_ state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just _ -> return (Just 0)

-- One token per call. A failed step does not advance the logical prefix;
-- retry overwrites the same cache row in every layer.
decode :: Decoder -> Int -> IO [Float]
decode (Decoder c wg bs caches state) token = modifyMVar state $ \p -> case p of
    Nothing -> error "closed decoder"
    Just pos -> do
        unless (pos < contextLength c && token >= 0 && token < vocabSize c) (error "invalid decode position or token")
        e <- case lookup 0 bs of Nothing -> error "missing embedding"; Just b -> return b
        logits <- S.gatherRows e (vocabSize c) m [token] $ \x ->
            go pos 0 caches x
        return (Just (pos+1),logits)
  where
    m = modelDim c; h = queryHeads c; j = kvHeads c; d = m `div` h; width = j*d
    key = 1 + maximum (0:map fst bs)
    run g bindings action = case S.compile g of
        Left e -> error e
        Right plan -> S.withBorrowedBindings plan bindings action
    go _ _ [] x = run (do
        w <- wg
        a <- external [1,m] key
        rmsnorm (normEps c) (finalNorm w) a >>= linear (outputWeight w)) ((key,x):bs) S.runSession
    go pos i ((kc,vc):rest) x = S.withBuffer width $ \kt -> S.withBuffer width $ \vt -> do
        let project isKey = do
                w <- wg
                let l = layers w !! i
                a <- external [1,m] key >>= rmsnorm (normEps c) (attNorm l)
                z <- linear (if isKey then wk l else wv l) a >>= reshape [1,j,d]
                if isKey then rope (ropeBase c) pos z else return z
        run (project True) ((key,x):bs) (\s -> S.runInto s kt)
        run (project False) ((key,x):bs) (\s -> S.runInto s vt)
        append pos kc kt
        append pos vc vt
        S.withBuffer m $ \y -> do
            let graph = do
                    w <- wg
                    let l = layers w !! i
                    a <- external [1,m] key
                    q <- rmsnorm (normEps c) (attNorm l) a >>= linear (wq l) >>= reshape [1,h,d] >>= rope (ropeBase c) pos
                    k <- external [pos+1,j,d] (key+1)
                    v <- external [pos+1,j,d] (key+2)
                    z <- attention pos q k v >>= reshape [1,m] >>= linear (wo l)
                    r <- add a z
                    f <- rmsnorm (normEps c) (ffnNorm l) r >>= swiglu (w1 l) (w2 l) (w3 l)
                    add r f
            run graph ((key,x):(key+1,kc):(key+2,vc):bs) (\s -> S.runInto s y)
            go pos (i+1) rest y
    append pos dst src = S.withPtr src width $ \a -> S.withPtr dst ((pos+1)*width) $ \b -> copyArray (advancePtr b (pos*width)) a width
