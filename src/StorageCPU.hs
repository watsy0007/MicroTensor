{-# LANGUAGE ForeignFunctionInterface #-}
-- | Manage CPU storage, bindings, persistent sessions and generated execution.
module StorageCPU (checkIndices, FixedSession, withFixedOutputsIn, withBufferAt, withFixedOutputs, runFixed, profileFixed, directRoots, directOutputBytes, withGeneratedBindings, compileGenerated, withGeneratedSession, Generated, runPersistentResult, nativeArgmax, nativeSample, compileMany, profilePersistentManyInto, runPersistentManyInto, runManyInto, outputShapes, withPersistentBindings, PersistentSession, runPersistentInto, runPersistent, forcePlan, Plan, Session, Buffer, capacity, withBuffer, withPtr, gatherRows, writeBuffer, readBuffer, compile, compileWith, withSession, runSession, runInto, updateSlot, arenaElements, kernelCount, inputSlots, withSessionBindings, withBorrowedBindings, InputUpdate(..), execute, MemoryStats(..), memoryStats) where
import Tensor
import NodeIndex (index, findIndex)
import Runtime.Plan
import Compiler.Plan (compile, compileWith, compileMany, compileGenerated)
import Runtime.Backend (withPrepared)
import Runtime.Storage (validFloatCapacity)
import Data.Int (Int64)
import Foreign.Marshal.Utils (with)
import Foreign.Storable (peek)
import Foreign.Ptr (Ptr, nullPtr)
import Control.Concurrent.MVar (MVar, newMVar, withMVar, modifyMVar_)
import Data.List (sort, sortBy, group)
import Foreign.Marshal.Array (mallocArray, withArray, pokeArray, peekArray, advancePtr, copyArray)
import Foreign.Marshal.Alloc (free)
import Control.Exception (bracket, Exception, catch, throwIO, mask_)
import Data.IORef (newIORef, readIORef, modifyIORef')
import Control.Monad (unless)

foreign import ccall "mt_fill" cFill :: Ptr Float -> Int64 -> Float -> IO ()
foreign import ccall "mt_copy" cCopy :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO ()
foreign import ccall "mt_fuse_slots" cFuse :: Ptr Float -> Ptr (Ptr Float) -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_reduce" cReduce :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Int64 -> Int64 -> IO ()
foreign import ccall "mt_matmul13" cMatmul :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> IO ()

foreign import ccall "mt_batch_matmul" cBatchMatmul :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Ptr Int64 -> IO ()
foreign import ccall "mt_embedding" cEmbedding :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> IO Int64

data InvalidIndex = InvalidIndex deriving (Show)
instance Exception InvalidIndex

checkIndices :: IO (Either String a) -> IO (Either String a)
checkIndices action = catch action (\InvalidIndex -> return (Left "invalid embedding ID"))

foreign import ccall "mt_prefix_scores" cScores :: Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO Int64
foreign import ccall "mt_prefix_softmax" cSoftmax :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> IO Int64
foreign import ccall "mt_prefix_values" cValues :: Ptr Float -> Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO Int64

checkedPrefix action = do
    ok <- action
    unless (ok == 1) (error "invalid runtime context extent")

-- A scoped allocation; Nothing marks a closed handle.
data Buffer = Buffer Int (MVar (Maybe (Ptr Float)))
data Session = Session Plan (MVar (Maybe ([(NodeId,Ptr Float)], [IO ()], Ptr Float, [Ptr Float -> IO ()])))
capacity :: Buffer -> Int
capacity (Buffer n _) = n

withBuffer :: Int -> (Buffer -> IO a) -> IO a
withBuffer n action
    | not (validFloatCapacity (toInteger n)) = error "invalid buffer capacity"
    | otherwise = bracket (mallocArray n >>= \p -> cFill p (i64 n) 0 >> newMVar (Just p)) close (action . Buffer n)
  where close v = modifyMVar_ v $ \p -> case p of Nothing -> return Nothing; Just q -> free q >> return Nothing
-- The caller owns this zeroed range until the callback returns. Invalidate
-- escaped handles before the enclosing arena can be released.
withBufferAt :: Ptr Float -> Int -> (Buffer -> IO a) -> IO a
withBufferAt p n action
    | not (validFloatCapacity (toInteger n)) = error "invalid buffer capacity"
    | otherwise = bracket (newMVar (Just p)) close (action . Buffer n)
  where close v = modifyMVar_ v (\_ -> return Nothing)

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

i64 :: Int -> Int64
i64 = fromIntegral
at i xs = case findIndex i xs of Just x -> x; Nothing -> error "invalid indexed plan reference"
get i xs = case lookup i xs of Just x -> x; Nothing -> error "invalid plan reference"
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

inputPins (Plan _ ts _ _ _) bindings = do
    let keys = [(key,numel sh) | (Plain (Node _ sh (External key)),_) <- ts]
    unless (all ((==1) . length) (group (sort (map fst keys)))) (error "duplicate persistent external key")
    pins <- mapM (\(key,n) -> case lookup key bindings of
        Nothing -> error "missing persistent binding"
        Just b -> withPtr b n (\p -> return (b,n,p))) keys
    return pins

orderedPins pins = do
    -- Duplicate physical buffers would deadlock when pinning.
    unless (all ((==1) . length) (group (sort [p | (_,_,p) <- pins]))) (error "aliased persistent bindings")
    return (sortBy (\(_,_,a) (_,_,b) -> compare a b) pins)

preparePersistent gen plan bindings action = do
    pins <- inputPins plan bindings >>= orderedPins
    sessionBindingsGenerated gen 2 plan bindings $ \session -> action (PersistentSession session pins)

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

sessionBindingsGenerated gen mode = prepareStorage Nothing [] gen mode

-- Bind only unique, materialized roots. A view of such a root may still
-- be read by another command, so redirect all its aliases in resolve.
directRoots :: Plan -> [NodeId]
directRoots (Plan _ ts env out _) =
    [i | o <- out, let i = nodeId o, length (filter (==i) ids) == 1,
         Just (View r _ s st) <- [lookup i env], r == i, st == strides s,
         i `elem` produced]
  where
    ids = map nodeId out
    produced = [tid t | (t,_) <- ts, case t of
        Plain (Node _ _ (Input _)) -> False
        Plain (Node _ _ (External _)) -> False
        _ -> True]

directOutputBytes :: Plan -> Integer
directOutputBytes plan@(Plan _ _ _ out _) =
    4 * sum [toInteger (numel (shape o)) | o <- out, nodeId o `elem` roots]
  where roots = directRoots plan

-- Keep the fixed destinations private. Every execution locks all buffers
-- together in pointer order, including outputs that still need a copy.
data FixedSession = FixedSession PersistentSession [Ptr Float]

withFixedOutputs :: Generated -> Bool -> Plan -> [(StorageId,Buffer)] -> [Buffer] -> (FixedSession -> IO a) -> IO a
withFixedOutputs = withFixedOutputsIn Nothing

withFixedOutputsIn :: Maybe Buffer -> Generated -> Bool -> Plan -> [(StorageId,Buffer)] -> [Buffer] -> (FixedSession -> IO a) -> IO a
withFixedOutputsIn workspace gen direct plan@(Plan _ _ _ out _) bindings bs action = do
    src <- inputPins plan bindings
    unless (length out == length bs) (error "output count mismatch")
    dst <- mapM (\(o,b) -> let n = numel (shape o) in withPtr b n (\p -> return (b,n,p))) (zip out bs)
    pins <- orderedPins (src ++ dst)
    let roots = if direct then directRoots plan else []
        outputs = [(nodeId o,p) | (o,(_,_,p)) <- zip out dst]
        bound = [(i,p) | (i,p) <- outputs, i `elem` roots]
        copied = [p | (i,p) <- outputs, i `notElem` roots]
    prepareStorage workspace bound gen 2 plan bindings $ \session ->
        action (FixedSession (PersistentSession session pins) copied)

runFixedUsing run (FixedSession (PersistentSession session pins) dst) =
    withPins pins $ withLive session $ \(_,commands,_,copies) ->
        run commands (sequence_ (zipWith ($) copies dst))

runFixed :: FixedSession -> IO ()
runFixed = runFixedUsing (\commands output -> sequence_ commands >> output)

profileFixed :: IO Int64 -> [Int] -> FixedSession -> IO [Int64]
profileFixed now counts = runFixedUsing (timed now counts)

withWorkspace Nothing n = bracket (mallocArray n) free
withWorkspace (Just b) n = withPtr b n

-- One cleanup scope for all command descriptors and constants. A nested
-- bracket per array exhausts the MicroHs native stack on Transformer graphs.
prepareStorage workspace bound gen mode plan bindings action =
    bracket (newIORef []) (\owned -> readIORef owned >>= sequence_) $ \owned ->
        prepareCommands owned workspace bound gen mode plan bindings action

prepareCommands owned workspace bound gen mode plan@(Plan n ts env out _) bindings action = withWorkspace workspace (max 1 n) $ \arena ->
    withResult out $ \result ->
    inputs ts [] $ \roots ->
    let buffers = index (reverse roots)
        resolve (View r o _ _) = case findIndex r buffers of
            Just p -> advancePtr p o
            Nothing -> case lookup r bound of
                Nothing -> advancePtr arena o
                Just p -> let View _ base _ _ = at r views in advancePtr p (o-base)
        ptr a = resolve (at a views)
        count = 1 + maximum (map fst env)
        -- Keep original slot numbers, including gaps left by fusion.
        pointers = [maybe arena resolve (findIndex i views) | i <- [0..count-1]]
        copies [] acc k = k (reverse acc)
        copies (o:rest) acc k | nodeId o `elem` map fst bound = copies rest acc k
        copies (o:rest) acc k = let View _ _ os ost = at (nodeId o) views in
            withInts os $ \ds -> withInts ost $ \ss ->
                copies rest ((\dst -> cCopy dst (ptr (nodeId o)) (i64 (numel os)) (i64 (length os)) ds ss):acc) k
    in withArray pointers $ \table -> copies out [] $ \cs ->
       prepare ptr table ts [] $ \commands ->
           bracket (newMVar (Just (roots,commands,result,cs))) (\v -> modifyMVar_ v (\_ -> return Nothing)) (action . Session plan)
  where
    -- Only single-output readback uses a result buffer. Multi-output
    -- commands copy directly into caller-owned destinations.
    withResult [o] f = bracket (mallocArray (numel (shape o))) free f
    withResult _ f = f nullPtr
    allocate size = mask_ $ do
        p <- mallocArray size
        modifyIORef' owned (free p:)
        return p
    withInts xs f = do
        p <- allocate (length xs)
        pokeArray p (map i64 xs)
        f p
    -- Allocation prepends views in reverse emission order. Keep the list
    -- unchanged for the generated-kernel callback.
    views = index (reverse env)
    inputs [] acc k = k acc
    inputs ((Plain (Node i s (Input xs)),_):rest) acc k = do
        p <- allocate (numel s)
        pokeArray p xs
        inputs rest ((i,p):acc) k
    inputs ((Plain (Node i s (External key)),_):rest) acc k = case lookup key bindings of
        Nothing -> error "missing external storage binding"
        Just b | mode == 1 -> withPtr b (numel s) $ \p -> inputs rest ((i,p):acc) k
        Just b | mode == 2 -> do
            p <- withPtr b (numel s) return
            inputs rest ((i,p):acc) k
        Just b -> do
            p <- allocate (numel s)
            withPtr b (numel s) $ \src -> copyArray p src (numel s)
            inputs rest ((i,p):acc) k
    inputs (_:rest) acc k = inputs rest acc k
    prepare _ _ [] acc k = k (reverse acc)
    prepare ptr table ((t,_):rest) acc k =
      let p=ptr (tid t); s=tshape t; count=i64 (numel s); rank=i64 (length s)
          sh a=let View _ _ dims _=at a views in dims
          steps a=let View _ _ _ st=at a views in st
          next cmd=prepare ptr table rest (cmd:acc) k
          -- An arena-backed training kernel may cover a sequence of
          -- matrix products, scalar fills and fused expressions.
          optional cmd = case workspace of
              Nothing -> next cmd
              Just _ -> do
                  generated <- gen env t p table
                  next (maybe cmd id generated)
          required=do
              cmd <- gen env t p table
              case cmd of
                  Just c -> next c
                  Nothing -> error "generated reduction requires AOT kernel"
          rows scatter n a ids =
              let [rs,cs] = steps a
                  w = last s
              in next $ do
                  ok <- cEmbedding p (ptr a) (ptr ids) (i64 n) (i64 w) (i64 (head (sh ids)))
                            (i64 rs) (i64 cs) (i64 (head (steps ids))) scatter
                  unless (ok == 1) (throwIO InvalidIndex)
          copy a=withInts (sh a) $ \ds -> withInts (steps a) $ \ss -> optional (cCopy p (ptr a) count (i64 (length (sh a))) ds ss)
          reduce a axis mx=withInts s $ \ds -> withInts (steps a) $ \ss -> optional (cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx)
      in case t of
        Fused _ _ e -> do
            generated <- gen env t p table
            case generated of
                Just cmd -> next cmd
                Nothing -> let code=encode views s e; len=length code `div` (length s+2) in
                    withInts s $ \ds -> withInts code $ \cs -> allocate len >>= \stack -> next (cFuse p table count rank ds cs (i64 len) stack)
        Reduced _ _ _ _ _ -> required
        RowFused _ _ _ _ _ _ _ -> required
        Plain (Node _ _ op) -> case op of
            External _ -> next (return ())
            Input _ -> next (return ())
            Fill x -> optional (cFill p count x)
            Reshape a -> copy a
            Sum axis a -> reduce a axis 0
            Maximum axis a -> reduce a axis 1
            PrefixScores a b n -> let [_,h,d]=sh a; [cap,j,_]=sh b in
                withInts (steps a) $ \sa -> withInts (steps b) $ \sb -> next (checkedPrefix (cScores p (ptr a) (ptr b) (ptr n) (i64 h) (i64 j) (i64 d) (i64 cap) sa sb))
            PrefixSoftmax a n -> let [h,cap]=sh a in
                withInts (steps a) $ \sa -> next (checkedPrefix (cSoftmax p (ptr a) (ptr n) (i64 h) (i64 cap) sa))
            PrefixValues a b n -> let [h,cap]=sh a; [_,j,d]=sh b in
                withInts (steps a) $ \sa -> withInts (steps b) $ \sb -> next (checkedPrefix (cValues p (ptr a) (ptr b) (ptr n) (i64 h) (i64 j) (i64 d) (i64 cap) sa sb))
            GatherRows a ids -> rows 0 (head (sh a)) a ids
            ScatterRows n a ids -> rows 1 n a ids
            MatMul a b | rank > 2 ->
                withInts s $ \ds -> withInts (steps a) $ \sa -> withInts (steps b) $ \sb ->
                    optional (cBatchMatmul p (ptr a) (ptr b) (i64 (product (init (init s))))
                          rank (i64 (last (sh a))) ds sa sb)
            MatMul a b -> let [ar,ac]=steps a; [br,bc]=steps b in optional (cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1)) (i64 ar) (i64 ac) (i64 br) (i64 bc))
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


-- Output buffers must be private to the caller during execution.
runManyInto :: Session -> [Buffer] -> IO ()
runManyInto = runManyUsing (\cmds output -> sequence_ cmds >> output)

runManyUsing :: ([IO ()] -> IO () -> IO a) -> Session -> [Buffer] -> IO a
runManyUsing run session@(Session plan _) bs = do
    let sizes = map numel (outputShapes plan)
    unless (length sizes == length bs) (error "output count mismatch")
    ps <- sequence [withPtr b n return | (b,n) <- zip bs sizes]
    unless (length (group (sort ps)) == length ps) (error "aliased outputs")
    withLive session $ \(_,commands,_,copies) -> do
        run commands $ sequence_ [withPtr b n copy | (b,n,copy) <- zip3 bs sizes copies]

runPersistentManyInto :: PersistentSession -> [Buffer] -> IO ()
runPersistentManyInto = persistentUsing runManyInto

persistentUsing run (PersistentSession session pins) bs = do
    mapM_ (\b -> withPtr b 0 $ \p -> unless (all (\(_,_,q) -> p /= q) pins) (error "persistent output aliases input")) bs
    withPins pins (run session bs)

-- Time contiguous ranges without exposing borrowed command pointers.
-- Pre-split the list spine before taking timestamps. The final interval
-- covers any remaining output copies.
profilePersistentManyInto :: IO Int64 -> [Int] -> PersistentSession -> [Buffer] -> IO [Int64]
profilePersistentManyInto now counts = persistentUsing (runManyUsing (timed now counts))

timed :: IO Int64 -> [Int] -> [IO ()] -> IO () -> IO [Int64]
timed now counts cmds output = do
    unless (all (>=0) counts && sum counts == length cmds) (error "profile range mismatch")
    let groups [] _ = []
        groups (n:ns) xs = let (front,rest) = splitAt n xs in front : groups ns rest
        ranges = groups counts cmds
    sum (map length ranges) `seq` return ()
    start <- now
    ends <- mapM (\cs -> sequence_ cs >> now) ranges
    output
    stop <- now
    let times = zipWith (-) (ends ++ [stop]) (start:ends)
    unless (start >= 0 && all (>=0) times) (error "profile clock failed")
    return times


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
