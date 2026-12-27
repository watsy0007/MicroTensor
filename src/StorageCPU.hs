{-# LANGUAGE ForeignFunctionInterface #-}
-- | Compile tensor graphs and manage CPU storage, bindings, persistent sessions and generated execution.
module StorageCPU (withGeneratedBindings, compileGenerated, withGeneratedSession, Generated, runPersistentResult, nativeArgmax, nativeSample, compileMany, runPersistentManyInto, runManyInto, outputShapes, withPersistentBindings, PersistentSession, runPersistentInto, runPersistent, forcePlan, Plan, Session, Buffer, withBuffer, withPtr, gatherRows, writeBuffer, readBuffer, compile, compileWith, withSession, runSession, runInto, updateSlot, arenaElements, kernelCount, inputSlots, withSessionBindings, withBorrowedBindings, InputUpdate(..), execute, MemoryStats(..), memoryStats) where
import Tensor
import NodeIndex (index, findIndex)
import Runtime.Plan
import Runtime.Dependency (useCounts, reachable)
import Runtime.Memory (allocateSlot)
import Runtime.Backend (withPrepared)
import Runtime.Storage (validFloatCapacity)
import Data.Int (Int64)
import Foreign.Marshal.Utils (with)
import Foreign.Storable (peek)
import Data.List (foldl')
import Foreign.Ptr (Ptr)
import Control.Concurrent.MVar (MVar, newMVar, withMVar, modifyMVar_)
import Data.List (sort, sortBy, group, groupBy)
import Foreign.Marshal.Array (mallocArray, withArray, pokeArray, peekArray, advancePtr, copyArray)
import Foreign.Marshal.Alloc (free)
import Control.Exception (bracket)
import Control.Monad (unless)

foreign import ccall "mt_fill" cFill :: Ptr Float -> Int64 -> Float -> IO ()
foreign import ccall "mt_copy" cCopy :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO ()
foreign import ccall "mt_fuse_slots" cFuse :: Ptr Float -> Ptr (Ptr Float) -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_reduce" cReduce :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Int64 -> Int64 -> IO ()
foreign import ccall "mt_matmul13" cMatmul :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> IO ()

foreign import ccall "mt_prefix_scores" cScores :: Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO Int64
foreign import ccall "mt_prefix_softmax" cSoftmax :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> IO Int64
foreign import ccall "mt_prefix_values" cValues :: Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO Int64

checkedPrefix action = do
    ok <- action
    unless (ok == 1) (error "invalid runtime context extent")

-- Force plan structure without serializing it or forcing input float payloads.
forcePlan :: Plan -> ()
forcePlan (Plan n ts env out mutable) = n `seq` foldl' (\z (t,o) -> forceTask t `seq` o `seq` z) () ts `seq` foldl' (\z (i,View r o s st) -> i `seq` r `seq` o `seq` ints s `seq` ints st `seq` z) () env `seq` foldl' (\z t -> nodeId t `seq` ints (shape t) `seq` z) () out `seq` ints mutable
  where
    ints = foldl' (\z x -> x `seq` z) ()
    forceTask (Plain (Node i s op)) = i `seq` ints s `seq` op `seq` ints (opRefs op)
    forceTask (Fused i s e) = i `seq` ints s `seq` expr e
    forceTask (Reduced i s op d e) = i `seq` ints s `seq` op `seq` d `seq` expr e
    forceTask (RowFused i s op d e r ep) = i `seq` ints s `seq` op `seq` d `seq` expr e `seq` r `seq` expr ep
    expr (Load i) = i `seq` ()
    expr (U u a) = u `seq` expr a
    expr (B b a c) = b `seq` expr a `seq` expr c
-- A scoped allocation; Nothing marks a closed handle.
data Buffer = Buffer Int (MVar (Maybe (Ptr Float)))
data Session = Session Plan (MVar (Maybe ([(NodeId,Ptr Float)], [IO ()], Ptr Float, [Ptr Float -> IO ()])))
withBuffer :: Int -> (Buffer -> IO a) -> IO a
withBuffer n action
    | not (validFloatCapacity (toInteger n)) = error "invalid buffer capacity"
    | otherwise = bracket (mallocArray n >>= \p -> cFill p (i64 n) 0 >> newMVar (Just p)) close (action . Buffer n)
  where close v = modifyMVar_ v $ \p -> case p of Nothing -> return Nothing; Just q -> free q >> return Nothing
withPtr (Buffer n v) count f = withMVar v $ \p -> case p of
    Just q | count >= 0 && count <= n -> f q
    _ -> error "closed or undersized buffer"
writeBuffer b xs = withPtr b (length xs) $ \p -> pokeArray p xs
readBuffer b n = withPtr b n $ \p -> peekArray n p

-- Copy selected contiguous rows into a distinct scoped buffer.
gatherRows :: Buffer -> Int -> Int -> [Int] -> (Buffer -> IO a) -> IO a
gatherRows src rows cols ids action
    | not (validShape [rows,cols] && validShape [length ids,cols]) || any (\i -> i < 0 || i >= rows) ids = error "invalid gather"
    | otherwise = withBuffer (length ids*cols) $ \dst -> do
        withPtr src (rows*cols) $ \p -> withPtr dst (length ids*cols) $ \q ->
            sequence_ [copyArray (advancePtr q (j*cols)) (advancePtr p (i*cols)) cols | (j,i) <- zip [0..] ids]
        action dst

arenaElements (Plan n _ _ _ _) = n
kernelCount (Plan _ ts _ _ _) = length [() | (t,_) <- ts, case t of Plain (Node _ _ (Input _)) -> False; Plain (Node _ _ (External _)) -> False; _ -> True]
inputSlots (Plan _ ts _ _ _) = [(tid t,tshape t) | (t,_) <- ts, Plain (Node _ _ (Input _)) <- [t]]
strides s = tail (scanr (*) 1 s)
i64 :: Int -> Int64
i64 = fromIntegral
leaves (Load a) = [a]
leaves (U _ a) = leaves a
leaves (B _ a b) = leaves a ++ leaves b
tid (Plain (Node i _ _)) = i
tid (Fused i _ _) = i
tid (Reduced i _ _ _ _) = i
tid (RowFused i _ _ _ _ _ _) = i
tshape (Plain (Node _ s _)) = s
tshape (Fused _ s _) = s
tshape (Reduced _ s _ _ _) = s
tshape (RowFused _ s _ _ _ _ _) = s
deps (Plain (Node _ _ op)) = opRefs op
deps (Fused _ _ e) = leaves e
deps (Reduced _ _ _ _ e) = leaves e
deps (RowFused _ _ _ _ e r ep) = leaves e ++ filter (/= r) (leaves ep)
groupByKey = groupBy (\a b -> fst a == fst b)
at i xs = case findIndex i xs of Just x -> x; Nothing -> error "invalid indexed plan reference"
get i xs = case lookup i xs of Just x -> x; Nothing -> error "invalid plan reference"
-- Fuse only single-consumer elementwise nodes; cap expression size to bound interpreter overhead.
compile :: Graph Tensor -> Either String Plan
compile = compileWith []
-- Only explicitly designated input nodes may be updated.
compileWith :: [NodeId] -> Graph Tensor -> Either String Plan
compileWith mutable g = do
    (out,ns) <- runStorageGraphMany (fmap (:[]) g)
    compileNodes False mutable out ns

compileMany :: Graph [Tensor] -> Either String Plan
compileMany g = do
    (out,ns) <- runStorageGraphMany g
    let (os,nodes) = cseGraph out ns
    compileNodes False [] os nodes

compileGenerated :: Graph [Tensor] -> Either String Plan
compileGenerated g = do
    (out,ns) <- runStorageGraphMany g
    let (os,nodes) = cseGraph out ns
    compileNodes True [] os nodes

-- Compile in dependency order: fuse, prune, resolve views, compute last uses,
-- then allocate arena slots. External and input roots own no arena space.
compileNodes generated mutable out ns = do
    let table = index [(i,(s,op)) | Node i s op <- ns]
        counts = index (useCounts (map nodeId out) [(i,opRefs op) | Node i _ op <- ns])
        uses a = case findIndex a counts of Just n -> n; Nothing -> 0
        expr depth a = case findIndex a table of
            Just (_,Unary u b) | depth > 0 && uses a == 1 -> U u (expr (depth-1) b)
            Just (_,Binary b x y) | depth > 0 && uses a == 1 -> B b (expr (depth-1) x) (expr (depth-1) y)
            _ -> Load a
        reduction a = case findIndex a table of
            Just ([rows,1],Sum 1 b) -> source rows SumRows b
            Just ([rows,1],Maximum 1 b) -> source rows MaxRows b
            _ -> Nothing
        source rows op b = case findIndex b table of
            Just ([r,d],_) | r == rows -> Just (rows,d,op,expr 4 b)
            _ -> Nothing
        -- Only a single row-local reduction, with matching rank-2 output.
        -- Other consumers remain reachable through their original dependencies.
        fuse i s e = case (generated,s,group (sort (leaves e))) of
            (True,[rows,cols],ls) -> case [(a,d,op,p) | a:_ <- ls, uses a == 1,
                Just (r,d,op,p) <- [reduction a], r == rows, d == cols] of
                [(a,d,op,p)] -> RowFused i s op d p a e
                _ -> Fused i s e
            _ -> Fused i s e
        task n@(Node i s op) = case op of
            Unary u a -> fuse i s (U u (expr 4 a))
            Binary b a c -> fuse i s (B b (expr 4 a) (expr 4 c))
            _ | generated, Just (_,d,r,p) <- reduction i -> Reduced i s r d p
            _ -> Plain n
        -- Reverse reachability removes inlined and dead nodes.
        tasks = reachable tid deps (map nodeId out) (map task ns)
        -- Resolve aliases before liveness: every reader extends the root lifetime.
        layout t = case t of
            Plain (Node _ s (Permute axes a)) -> let View r o _ st = at a logical in Just (View r o s (map (st !!) axes))
            Plain (Node _ s (Expand a)) -> let View r o old st = at a logical in Just (View r o s (broadcastSteps s old st))
            Plain (Node _ s (Reshape a)) -> let View r o old st = at a logical in if st == strides old then Just (View r o s (strides s)) else Nothing
            Plain (Node _ s (Slice axis start a)) -> let View r o _ st = at a logical in Just (View r (o + start * (st !! axis)) s st)
            _ -> Nothing
        -- Tasks retain increasing IDs after pruning. Aliases refer only to earlier tasks.
        logical = index [(tid t,maybe (View (tid t) 0 (tshape t) (strides (tshape t))) id (layout t))
                        | t <- tasks]
        root a = let View r _ _ _ = at a logical in r
        lasts = index [(fst (head xs),maximum (map snd xs)) | xs <- groupByKey (sort ([(root (nodeId o),length tasks+1) | o <- out] ++ [(root a,j) | (j,t) <- zip [1..] tasks,a <- deps t]))]
        lastUse a = case findIndex a lasts of Just j -> j; Nothing -> 0
        alloc (total,slots,placed,env) (j,t) =
            let View r delta s st = at (tid t) logical in
            if r /= tid t then let View _ o _ _ = get r env in (total,slots,placed,(tid t,View r (o+delta) s st):env)
            else case t of
              Plain (Node _ _ (External _)) -> (total,slots,(t,0):placed,(r,View r 0 s st):env)
              Plain (Node _ _ (Input _)) -> (total,slots,(t,0):placed,(r,View r 0 s st):env)
              _ -> let (o,newTotal,slots') = allocateSlot total slots j (lastUse r) (numel s)
                   in (newTotal,slots',(t,o):placed,(r,View r o s st):env)
        bound=sum [toInteger (numel (tshape t)) | t <- tasks]
    if bound > toInteger (maxBound :: Int) `div` 4 then Left "arena overflow" else
        let (n,_,ts,env)=foldl' alloc (0,[],[],[]) (zip [1..] tasks)
        in if all (`elem` [i | (Plain (Node i _ (Input _)),_) <- ts]) mutable
           then Right (Plan n (reverse ts) env out mutable) else Left "invalid mutable slot"

-- Right-align source axes; missing and singleton axes broadcast with stride zero.
broadcastSteps target source st = let pad=length target-length source in replicate pad 0 ++ zipWith (\d k -> if d==1 then 0 else k) source st
withInts xs = withArray (map i64 xs)
-- Postorder instruction stream consumed by the native fused interpreter.
-- Keep opcode numbers and instruction widths synchronized with the native ABI.
encode env s e = case e of
    Load a -> let View _ _ sh st=at a env in let bs = broadcastSteps s sh st; op = if all (==0) bs then 10 else if bs == strides s then 9 else 0 in [op,a] ++ bs
    U u a -> encode env s a ++ instr (case u of Neg->1; Exp->2; Log->3; Sqrt->4)
    B b a c -> encode env s a ++ encode env s c ++ instr (case b of Add->5; Sub->6; Mul->7; Div->8)
  where instr k = k:replicate (length s+1) 0

-- Input roots have independent allocations and are initialized once.
-- Session lock serializes execution, updates and close; escaped handles fail safely.
withSession :: Plan -> (Session -> IO a) -> IO a
withSession plan = withSessionBindings plan []

withSessionBindings :: Plan -> [(StorageId,Buffer)] -> (Session -> IO a) -> IO a
withSessionBindings = sessionBindings False

-- Borrowed buffers must be distinct, and must not be accessed by the callback.
-- Locks pin their lifetime until the scoped session closes.
withBorrowedBindings :: Plan -> [(StorageId,Buffer)] -> (Session -> IO a) -> IO a
withBorrowedBindings plan@(Plan _ ts _ _ _) bindings action = do
    let keys = [key | (Plain (Node _ _ (External key)),_) <- ts]
    unless (all ((==1) . length) (group (sort keys))) (error "duplicate borrowed external key")
    withPersistentBindings plan bindings $ \(PersistentSession session pins) -> withPins pins (action session)

-- Prepared sessions borrow fixed buffer identities. Re-pin all inputs for each
-- execution, so closing a buffer before the session cannot cause a dangling read.
data PersistentSession = PersistentSession Session [(Buffer,Int,Ptr Float)]
withPersistentBindings :: Plan -> [(StorageId,Buffer)] -> (PersistentSession -> IO a) -> IO a
withPersistentBindings = withGeneratedBindings (\_ _ _ _ -> return Nothing)

withGeneratedBindings :: Generated -> Plan -> [(StorageId,Buffer)] -> (PersistentSession -> IO a) -> IO a
withGeneratedBindings gen = withPrepared (preparePersistent gen)

preparePersistent gen plan@(Plan _ ts _ _ _) bindings action = do
    let keys = [(key,numel sh) | (Plain (Node _ sh (External key)),_) <- ts]
    unless (all ((==1) . length) (group (sort (map fst keys)))) (error "duplicate persistent external key")
    pins <- mapM (\(key,n) -> case lookup key bindings of
        Nothing -> error "missing persistent binding"
        Just b -> withPtr b n (\p -> return (b,n,p))) keys
    -- Duplicate physical buffers would deadlock when pinning.
    unless (all ((==1) . length) (group (sort [p | (_,_,p) <- pins]))) (error "aliased persistent bindings")
    sessionBindingsGenerated gen 2 plan bindings $ \session -> action (PersistentSession session (sortBy (\(_,_,a) (_,_,b) -> compare a b) pins))

withPins [] action = action
withPins ((b,n,p):rest) action = withPtr b n $ \q ->
    if p == q then withPins rest action else error "persistent binding changed"
runPersistentInto :: PersistentSession -> Buffer -> IO ()
runPersistentInto (PersistentSession session pins) dst = do
    -- Check output identity before acquiring input locks.
    withPtr dst 0 $ \p -> unless (all (\(_,_,q) -> p /= q) pins) (error "persistent output aliases input")
    withPins pins (runInto session dst)
runPersistent :: PersistentSession -> IO [Float]
runPersistent (PersistentSession session pins) = withPins pins (runSession session)

sessionBindings borrow = sessionBindingsMode (if borrow then 1 else 0)
sessionBindingsMode mode = sessionBindingsGenerated (\_ _ _ _ -> return Nothing) mode

-- Optional prepared dispatch; the default path remains the interpreter.
type Generated = [(NodeId,View)] -> Task -> Ptr Float -> Ptr (Ptr Float) -> IO (Maybe (IO ()))
withGeneratedSession :: Generated -> Plan -> (Session -> IO a) -> IO a
withGeneratedSession gen plan = sessionBindingsGenerated gen 0 plan []

sessionBindingsGenerated gen mode plan@(Plan n ts env out _) bindings action = bracket (mallocArray (max 1 n)) free $ \arena ->
    bracket (mallocArray (maximum (map (numel . shape) out))) free $ \result ->
    inputs ts [] $ \roots ->
    let buffers = index (reverse roots)
        resolve (View r o _ _) = case findIndex r buffers of
            Just p -> advancePtr p o
            Nothing -> advancePtr arena o
        ptr a = resolve (at a views)
        count = 1 + maximum (map fst env)
        -- Keep original slot numbers, including gaps left by fusion.
        pointers = [maybe arena resolve (findIndex i views) | i <- [0..count-1]]
        copies [] acc k = k (reverse acc)
        copies (o:rest) acc k = let View _ _ os ost = at (nodeId o) views in
            withInts os $ \ds -> withInts ost $ \ss ->
                copies rest ((\dst -> cCopy dst (ptr (nodeId o)) (i64 (numel os)) (i64 (length os)) ds ss):acc) k
    in withArray pointers $ \table -> copies out [] $ \cs ->
       prepare ptr table ts [] $ \commands ->
           bracket (newMVar (Just (roots,commands,result,cs))) (\v -> modifyMVar_ v (\_ -> return Nothing)) (action . Session plan)
  where
    -- Allocation prepends views in reverse emission order. Keep the list
    -- unchanged for the generated-kernel callback.
    views = index (reverse env)
    inputs [] acc k = k acc
    inputs ((Plain (Node i s (Input xs)),_):rest) acc k = bracket (mallocArray (numel s)) free $ \p -> do
        pokeArray p xs
        inputs rest ((i,p):acc) k
    inputs ((Plain (Node i s (External key)),_):rest) acc k = case lookup key bindings of
        Nothing -> error "missing external storage binding"
        Just b | mode == 1 -> withPtr b (numel s) $ \p -> inputs rest ((i,p):acc) k
        Just b | mode == 2 -> do
            p <- withPtr b (numel s) return
            inputs rest ((i,p):acc) k
        Just b -> bracket (mallocArray (numel s)) free $ \p -> do
            withPtr b (numel s) $ \src -> copyArray p src (numel s)
            inputs rest ((i,p):acc) k
    inputs (_:rest) acc k = inputs rest acc k
    prepare _ _ [] acc k = k (reverse acc)
    prepare ptr table ((t,_):rest) acc k =
      let p=ptr (tid t); s=tshape t; count=i64 (numel s); rank=i64 (length s)
          sh a=let View _ _ dims _=at a views in dims
          steps a=let View _ _ _ st=at a views in st
          next cmd=prepare ptr table rest (cmd:acc) k
          required=do
              cmd <- gen env t p table
              case cmd of
                  Just c -> next c
                  Nothing -> error "generated reduction requires AOT kernel"
          copy a=withInts (sh a) $ \ds -> withInts (steps a) $ \ss -> next (cCopy p (ptr a) count (i64 (length (sh a))) ds ss)
          reduce a axis mx=withInts s $ \ds -> withInts (steps a) $ \ss -> next (cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx)
      in case t of
        Fused _ _ e -> do
            generated <- gen env t p table
            case generated of
                Just cmd -> next cmd
                Nothing -> let code=encode views s e; len=length code `div` (length s+2) in
                    withInts s $ \ds -> withInts code $ \cs -> bracket (mallocArray len) free $ \stack -> next (cFuse p table count rank ds cs (i64 len) stack)
        Reduced _ _ _ _ _ -> required
        RowFused _ _ _ _ _ _ _ -> required
        Plain (Node _ _ op) -> case op of
            External _ -> next (return ())
            Input _ -> next (return ())
            Fill x -> next (cFill p count x)
            Reshape a -> copy a
            Sum axis a -> reduce a axis 0
            Maximum axis a -> reduce a axis 1
            PrefixScores a b n -> let [_,h,d]=sh a; [cap,j,_]=sh b in
                withInts (steps a) $ \sa -> withInts (steps b) $ \sb -> next (checkedPrefix (cScores p (ptr a) (ptr b) (ptr n) (i64 h) (i64 j) (i64 d) (i64 cap) sa sb))
            PrefixSoftmax a n -> let [h,cap]=sh a in
                withInts (steps a) $ \sa -> next (checkedPrefix (cSoftmax p (ptr a) (ptr n) (i64 h) (i64 cap) sa))
            PrefixValues a b n -> let [h,cap]=sh a; [_,j,d]=sh b in
                withInts (steps a) $ \sa -> withInts (steps b) $ \sb -> next (checkedPrefix (cValues p (ptr a) (ptr b) (ptr n) (i64 h) (i64 j) (i64 d) (i64 cap) sa sb))
            MatMul a b -> let [ar,ac]=steps a; [br,bc]=steps b in next (cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1)) (i64 ar) (i64 ac) (i64 br) (i64 bc))
            _ -> error "unexpected task"
withLive (Session _ v) f = withMVar v $ \p -> case p of Nothing -> error "closed session"; Just x -> f x
-- Explicit partial update of persistent input/state; unchanged slots retain values.
updateSlot :: Session -> NodeId -> Int -> Int -> Buffer -> IO ()
updateSlot session@(Session plan@(Plan _ _ _ _ mutable) _) i off n b = withLive session $ \(roots,_,_,_) ->
    case lookup i (inputSlots plan) of
        Just s | i `elem` mutable && off >= 0 && n >= 0 && off <= numel s && n <= numel s-off ->
            withPtr b n $ \src -> copyArray (advancePtr (get i roots) off) src n
        _ -> error "invalid slot update"
runInto :: Session -> Buffer -> IO ()
runInto session@(Session (Plan _ _ _ [out] _) _) b = withLive session $ \(_,commands,_,[copy]) ->
    withPtr b (numel (shape out)) $ \dst -> sequence_ commands >> copy dst
runInto _ _ = error "single output required"
runSession :: Session -> IO [Float]
runSession session@(Session (Plan _ _ _ [out] _) _) = withLive session $ \(_,commands,result,[copy]) -> do
    sequence_ commands
    copy result
    peekArray (numel (shape out)) result

runSession _ = error "single output required"

-- Updates and execution are serialized as one transaction (not rollback on failure).
data InputUpdate = InputUpdate NodeId Int Int Buffer
execute :: Session -> [InputUpdate] -> Buffer -> IO ()
execute session@(Session plan@(Plan _ _ _ [out] mutable) _) updates dst = withLive session $ \(roots,commands,_,[copy]) -> do
    -- Snapshot before mutation; no nested buffer locks, including reused output buffer.
    staged <- mapM (stage plan mutable) updates
    withPtr dst (numel (shape out)) $ \p -> do
        mapM_ (\(i,off,xs) -> pokeArray (advancePtr (get i roots) off) xs) staged
        sequence_ commands
        copy p
  where
    stage plan mutable (InputUpdate i off n b) = case lookup i (inputSlots plan) of
        Just s | i `elem` mutable && off >= 0 && n >= 0 && off <= numel s && n <= numel s-off -> do
            xs <- readBuffer b n
            return (i,off,xs)
        _ -> error "invalid slot update"

execute _ _ _ = error "single output required"

data MemoryStats = MemoryStats { constantBytes :: Integer, mutableBytes :: Integer, temporaryBytes :: Integer, outputBytes :: Integer } deriving (Show)
memoryStats :: Plan -> MemoryStats
memoryStats (Plan n ts _ out mutable) = MemoryStats (bytes False) (bytes True) (4 * toInteger n) (4 * sum (map (toInteger . numel . shape) out)) where
    bytes m = 4 * sum [toInteger (numel s) | (Plain (Node i s op),_) <- ts, isInput op, (i `elem` mutable) == m]
    isInput (Input _) = True
    isInput (External _) = True
    isInput _ = False


outputShapes :: Plan -> [Shape]
outputShapes (Plan _ _ _ os _) = map shape os

-- Output buffers must be private to the caller during execution.
runManyInto :: Session -> [Buffer] -> IO ()
runManyInto session@(Session plan _) bs = do
    let sizes = map numel (outputShapes plan)
    unless (length sizes == length bs) (error "output count mismatch")
    ps <- sequence [withPtr b n return | (b,n) <- zip bs sizes]
    unless (length (group (sort ps)) == length ps) (error "aliased outputs")
    withLive session $ \(_,commands,_,copies) -> do
        sequence_ commands
        sequence_ [withPtr b n copy | (b,n,copy) <- zip3 bs sizes copies]

runPersistentManyInto :: PersistentSession -> [Buffer] -> IO ()
runPersistentManyInto (PersistentSession session pins) bs = do
    mapM_ (\b -> withPtr b 0 $ \p -> unless (all (\(_,_,q) -> p /= q) pins) (error "persistent output aliases input")) bs
    withPins pins (runManyInto session bs)


-- The result pointer is borrowed only during this callback, under session/input locks.
runPersistentResult :: PersistentSession -> (Ptr Float -> Int -> IO a) -> IO a
runPersistentResult (PersistentSession session@(Session (Plan _ _ _ [out] _) _) pins) action =
    withPins pins $ withLive session $ \(_,commands,result,[copy]) -> do
        sequence_ commands
        copy result
        action result (numel (shape out))
runPersistentResult _ _ = error "single output required"

foreign import ccall "mt_argmax" cArgmax :: Ptr Float -> Int64 -> IO Int64
foreign import ccall "mt_sample" cSample :: Ptr Float -> Int64 -> Float -> Int64 -> Float -> Int64 -> Ptr Int64 -> IO Int64
nativeArgmax :: Ptr Float -> Int -> IO Int
nativeArgmax p n = do
    i <- cArgmax p (i64 n)
    if i < 0 then error "invalid logits" else return (fromIntegral i)
nativeSample :: Ptr Float -> Int -> Float -> Int -> Float -> Integer -> IO (Int,Integer)
nativeSample p n temp k prob seed = with (0 :: Int64) $ \next -> do
    i <- cSample p (i64 n) temp (i64 k) prob (fromInteger (1+(seed-1) `mod` 2147483646)) next
    if i < 0 then error "invalid sampling input or allocation failure" else do
        z <- peek next
        return (fromIntegral i, if temp == 0 then seed else toInteger z)
