{-# LANGUAGE ForeignFunctionInterface #-}
-- | Fixed-shape FP32 training on the native CPU backend.
module MicroTensor.Training
    ( Schema, Values, Model, Loss, Program, Session, Optimizer(..), compile, compileSeparate, compileCopied, compileReference, compileSGD, withSession
    , step, stepBuffers, profileBuffers, inspect, parameters, optimizerState, forward, valueAndGrad
    , saveCheckpoint, restoreCheckpoint
    ) where

import Data.Int (Int64)
import Foreign.Marshal.Array (advancePtr, copyArray, withArray)
import Control.Exception (bracket)
import Runtime.Plan (alignWorkspace, compactWorkspace)
import Runtime.Storage (validFloatCapacity)
import Foreign.C.String (CString, withCString)
import Foreign.Ptr (Ptr, nullPtr)
import Control.Concurrent.MVar (MVar, newMVar, modifyMVar, withMVar)
import Control.Monad (zipWithM, zipWithM_, unless)
import qualified Backend.OptimizerCPU as Fast
import qualified Backend.TrainingMetal as Metal
import qualified Compiler.Plan as P
import qualified Compiler.Training as Stats
import Optimizer (Optimizer(..), slots, update)
import qualified Autodiff as AD
import Expr (Expr(Ref, InvalidE), lower)
import qualified Tensor as T
import qualified StorageCPU as S

foreign import ccall "mt_all_finite" allFinite :: Ptr Float -> Int64 -> IO Int64

finite :: (String,T.Shape) -> S.Buffer -> IO Bool
finite (_,dims) b = S.withPtr b n $ \p -> fmap (==1) (allFinite p (fromIntegral n))
  where n = T.numel dims

type Schema = [(String,T.Shape)]
type Values = [(String,[Float])]
type Model = (String -> Expr) -> Expr
type Loss = Model

fieldNames :: Schema -> Schema -> Either String [String]
fieldNames ps inputs = do
    let names = map fst (ps ++ inputs)
    unless (all (\k -> not (null k) && length (filter (==k) names) == 1) names)
        (Left "training: empty or duplicate name")
    return names

lowerModel :: [String] -> [T.Tensor] -> Model -> T.Graph T.Tensor
lowerModel names ts model = lower (model get)
  where
    env = zip names ts
    get k = case lookup k env of
        Just t -> Ref t
        Nothing -> InvalidE ("training: unknown name " ++ k)

-- IDs are assigned by declaration order, independent of binding order or value.
-- The first schema holds trainable parameters, the second holds batch inputs.
data Program = Program Schema Schema Schema String S.Plan [(Int,Int,Int)] (Maybe Optimizer) Mode

data Mode = Reference | Copied | Separate | Direct deriving (Eq)

directOutputs mode = mode == Direct || mode == Separate

build :: Mode -> Maybe Optimizer -> Schema -> Schema -> Loss -> Either String Program
build mode opt ps inputs loss = do
    aux <- case opt of
        Nothing -> return []
        Just rule -> slots rule ps
    unless (not (null ps)) (Left "training: no parameters")
    names <- fieldNames ps inputs
    let fast = mode /= Reference && case opt of
            Just (Adam _ _ _ _) -> True
            Just (AdamW _ _ _ _ _) -> True
            _ -> False
    (original,phases) <- P.compileUpdates (if fast then length ps else 0) $ do
        -- Match the persistent bank layout. Only user fields are visible.
        ts <- zipWithM T.external (map snd (ps ++ aux ++ inputs)) [0..]
        let (weights,rest) = splitAt (length ps) ts
            (state,batch) = splitAt (length aux) rest
        y <- lowerModel names (weights ++ batch) loss
        f <- T.graphSize
        ds <- AD.gradients y weights
        b <- T.graphSize
        outputs <- case opt of
            Nothing -> return ds
            Just rule -> update rule weights ds state
        return (y:outputs,[f,b])
    let plan = if directOutputs mode
            then compactWorkspace (S.directRoots original) original
            else original
    unless (S.outputShapes plan == ([]:map snd (ps ++ aux))) (Left "training: output shapes")
    -- Force counts here so the canonical ID table can be collected.
    sum [a+b+c | (a,b,c) <- phases] `seq` S.forcePlan plan `seq`
        return (Program ps inputs aux (show (ps,inputs,aux,opt)) plan phases (if fast then opt else Nothing) mode)

inspect :: Program -> [(String,Integer)]
inspect (Program ps inputs aux _ plan phases adaptive mode) =
    ("direct_output_bytes",if directOutputs mode then S.directOutputBytes plan else 0) :
    ("optimizer.multi_output",if adaptive /= Nothing && mode == Direct then Fast.multiCount plan phases else 0) :
    ("optimizer.specialized",if adaptive /= Nothing then Fast.matches plan phases else 0) :
    Stats.inspectBound bound (map snd ps) (map snd inputs) (map snd aux) plan phases
  where bound = if directOutputs mode then S.directRoots plan else []

compile :: Optimizer -> Schema -> Schema -> Loss -> Either String Program
compile rule = build Direct (Just rule)

-- | Direct outputs with separate moment and weight loops.
compileSeparate :: Optimizer -> Schema -> Schema -> Loss -> Either String Program
compileSeparate rule = build Separate (Just rule)

-- | Separate optimizer kernels with explicit output copies for comparison.
compileCopied :: Optimizer -> Schema -> Schema -> Loss -> Either String Program
compileCopied rule = build Copied (Just rule)

-- | Original graph depth and interpreter for differential testing.
compileReference :: Optimizer -> Schema -> Schema -> Loss -> Either String Program
compileReference rule = build Reference (Just rule)

compileSGD :: Float -> Schema -> Schema -> Loss -> Either String Program
compileSGD = compile . SGD

bind :: Schema -> Values -> Either String [[Float]]
bind schema values = do
    unless (length schema == length values) (Left "training: binding count")
    mapM field schema
  where
    field (k,s) = case lookup k values of
        Just xs | length xs == T.numel s -> Right xs
        _ -> Left ("training: missing or wrong size for " ++ k)

buffers :: Schema -> ([S.Buffer] -> IO a) -> IO a
buffers [] f = f []
buffers ((_,s):rest) f = S.withBuffer (T.numel s) $ \b ->
    buffers rest (f . (b:))

readValues :: Schema -> [S.Buffer] -> IO Values
readValues = zipWithM (\(k,s) b -> do
    xs <- S.readBuffer b (T.numel s)
    return (k,xs))

execute :: S.PersistentSession -> S.Buffer -> [S.Buffer] -> IO Float
execute session out dst = do
    S.runPersistentManyInto session (out:dst)
    xs <- S.readBuffer out 1
    return (head xs)

-- | Evaluate a snapshot on native CPU without building a backward graph.
-- Returns the output shape and flat row-major values.
forward :: Schema -> Schema -> Model -> Values -> Values -> IO (Either String (T.Shape,[Float]))
forward ps inputs model weights batch = S.checkIndices $ case prepare of
    Left e -> return (Left e)
    Right (plan,dims,xs) -> buffers fields $ \src -> do
        zipWithM_ S.writeBuffer src xs
        S.withPersistentBindings plan (zip [0..] src) $ \session -> do
            ys <- S.runPersistent session
            return (Right (dims,ys))
  where
    fields = ps ++ inputs
    prepare = do
        names <- fieldNames ps inputs
        ws <- bind ps weights
        bs <- bind inputs batch
        plan <- P.compileMany $ do
            ts <- zipWithM T.external (map snd fields) [0..]
            y <- lowerModel names ts model
            return [y]
        case S.outputShapes plan of
            [dims] -> return (plan,dims,ws ++ bs)
            _ -> Left "training: expected one model output"

-- | One-shot diagnostic. Returns gradients in parameter declaration order.
valueAndGrad :: Schema -> Schema -> Loss -> Values -> Values -> IO (Either String (Float,Values))
valueAndGrad ps inputs loss initial batch = S.checkIndices $ case prepare of
    Left e -> return (Left e)
    Right (Program _ _ _ _ plan _ _ _, xs) ->
        buffers (ps ++ inputs) $ \src -> buffers ps $ \dst -> S.withBuffer 1 $ \out -> do
            zipWithM_ S.writeBuffer src xs
            S.withPersistentBindings plan (zip [0..] src) $ \session -> do
                y <- execute session out dst
                ds <- readValues ps dst
                return (Right (y,ds))
  where
    prepare = do
        p <- build Reference Nothing ps inputs loss
        ws <- bind ps initial
        bs <- bind inputs batch
        return (p,ws ++ bs)

-- Each prepared session pins a fixed source bank. Write the complete next
-- state into the other bank before switching. No weight lists on the hot path.
data Bank = Bank [S.Buffer] S.FixedSession [Int] (IO Bool)
data State = State String Int64 Bank Bank
data Session = Session Schema Schema Schema [S.Buffer] S.Buffer (MVar State)

foreign import ccall "mt_training_arena_enabled" arenaEnabled :: IO Int64
foreign import ccall "mt_training_arena_alloc" arenaAlloc :: Int64 -> IO (Ptr Float)
foreign import ccall "mt_training_arena_free" arenaFree :: Ptr Float -> IO ()

-- Slice a single allocation in schema order. Use Integer until the padded
-- total fits the native address space. Each slice begins on a 256-byte boundary.
sessionBuffers enabled inputs layout plan constants action =
    if enabled == 0
        then buffers inputs $ \batch -> buffers layout $ \a -> buffers layout $ \b ->
             S.withBuffer 1 $ \out -> S.withBuffer space $ \work -> action batch a b out work []
        else if not (validFloatCapacity total) then error "training arena overflow"
        else bracket (arenaAlloc (fromInteger total)) arenaFree $ \base -> do
            unless (base /= nullPtr) (error "training arena allocation failed")
            slices base sizes $ \bs ->
                let (batch,rest) = splitAt (length inputs) bs
                    (a,more) = splitAt (length layout) rest
                    (b,out:work:fixed) = splitAt (length layout) more
                in do
                    zipWithM_ S.writeBuffer fixed (map snd constants)
                    action batch a b out work (zip (map fst constants) fixed)
  where
    space = max 1 (S.arenaElements plan)
    sizes = map (T.numel . snd) (inputs ++ layout ++ layout) ++ [1,space] ++ map (length . snd) constants
    padded n = ((toInteger n + 63) `div` 64) * 64
    total = sum (map padded sizes)
    slices _ [] f = f []
    slices p (n:ns) f = S.withBufferAt p n $ \b ->
        slices (advancePtr p (fromInteger (padded n))) ns (f . (b:))

withSession :: Program -> Values -> (Session -> IO a) -> IO (Either String a)
withSession (Program ps inputs aux spec original phases adaptive mode) initial action = case bind ps initial of
    Left e -> return (Left e)
    Right ws -> do
        enabled <- arenaEnabled
        (plan,constants) <- if enabled == 0 then return (original,[])
            else Metal.shareLiterals (alignWorkspace original)
        sessionBuffers enabled inputs layout plan constants $ \batch a b out work fixed -> do
            -- Both allocators zero all slots, including bias corrections.
            zipWithM_ S.writeBuffer (take (length ps) a) ws
            let fast = adaptive /= Nothing
                direct = directOutputs mode
                gen | fast && mode == Direct = Fast.prepareMulti plan phases
                    | fast = Fast.prepare plan phases
                    | otherwise = \_ _ _ _ -> return Nothing
            (kernels,checked) <- if enabled == 0 then return (gen,Nothing)
                else Metal.prepare plan phases (if mode == Direct then adaptive else Nothing) gen
            let group = if enabled == 0 then (\f -> f kernels) else Metal.withGroups plan phases kernels
                prepare dispatch workspace src dst = S.withFixedOutputsIn workspace dispatch direct plan (zip [0..] (src ++ batch) ++ fixed) (out:dst)
            -- advance holds the state lock through execution and finite checks.
            -- Both bindings pin scratch for their entire nested lifetimes, so
            -- give the second binding its own lock over the same private range.
            let size = S.capacity work
            ptr <- S.withPtr work size return
            group $ \dispatch -> S.withBufferAt ptr size $ \alias ->
              prepare dispatch (Just work) a b $ \sa -> prepare dispatch (Just alias) b a $ \sb -> do
                let counts = [n | (_,_,n) <- phases]
                    valid dst = case checked of
                        Just result -> result
                        Nothing -> fmap and (zipWithM finite layout dst)
                state <- newMVar (State spec 0 (Bank a sa counts (valid b)) (Bank b sb counts (valid a)))
                fmap Right (action (Session ps inputs aux batch out state))
  where layout = ps ++ aux

-- | Return the loss before the update. A rejected batch leaves state unchanged.
step :: Session -> Values -> IO (Either String Float)
step s@(Session _ inputs _ batch _ _) values = case bind inputs values of
    Left e -> return (Left e)
    Right xs -> fmap (fmap fst) (advance Nothing s (zipWithM_ S.writeBuffer batch xs))

-- | Copy a complete native batch into private session buffers. The caller
-- owns the source buffers and must keep them stable for this call.
stepBuffers :: Session -> [(String,S.Buffer)] -> IO (Either String Float)
stepBuffers s values = fmap (fmap fst) (bufferStep Nothing s values)

-- | The clock must be monotonic in nanoseconds. The returned intervals
-- cover binding, forward, backward, update, output copies and checks.
profileBuffers :: IO Int64 -> Session -> [(String,S.Buffer)]
               -> IO (Either String (Float,[(String,Int64)]))
profileBuffers clock = bufferStep (Just clock)

bufferStep clock s@(Session _ inputs _ batch _ _) values =
    case mapM (\(k,_) -> lookup k values) inputs of
        Just src | length values == length inputs -> do
            let fields = zip3 (map (T.numel . snd) inputs) src batch
                copy (n,a,b) = S.withPtr a n $ \p -> S.withPtr b n $ \q -> copyArray q p n
            if all (\(n,a,_) -> S.capacity a == n) fields
                then advance clock s (mapM_ copy fields)
                else return (Left "training: wrong buffer size")
        _ -> return (Left "training: invalid buffer bindings")

advance :: Maybe (IO Int64) -> Session -> IO () -> IO (Either String (Float,[(String,Int64)]))
advance clock (Session _ _ _ _ out state) fill = S.checkIndices $
    modifyMVar state $ \old@(State spec n current@(Bank _ session counts check) next) -> do
        (y,finish) <- case clock of
            Nothing -> do
                fill
                S.runFixed session
                xs <- S.readBuffer out 1
                return (head xs,return [])
            Just now -> do
                start <- now
                fill
                bound <- now
                times <- S.profileFixed now counts session
                copied <- now
                xs <- S.readBuffer out 1
                let done = do
                        end <- now
                        let names = ["bind","forward","backward","optimizer","output","check","other"]
                            other = copied-bound-sum times
                        unless (start >= 0 && bound >= start && other >= 0 && end >= copied)
                            (error "invalid training clock")
                        return (zip names ([bound-start] ++ times ++ [end-copied,other]))
                return (head xs,done)
        valid <- check
        let good = not (isNaN y || isInfinite y) && valid
        stats <- good `seq` finish
        if not good
            then return (old,Left "training: non-finite loss or update")
            else if n == maxBound then return (old,Left "training: step overflow")
            else let nextStep = n+1 in nextStep `seq` return (State spec nextStep next current,Right (y,stats))

parameters :: Session -> IO Values
parameters (Session ps _ _ _ _ state) = withMVar state $ \(State _ _ (Bank src _ _ _) _) ->
    readValues ps (take (length ps) src)

-- | Explicit diagnostic snapshot. No state is copied out during training.
optimizerState :: Session -> IO Values
optimizerState (Session ps _ aux _ _ state) = withMVar state $ \(State _ _ (Bank src _ _ _) _) ->
    readValues aux (drop (length ps) src)

foreign import ccall "mt_training_io" checkpointIO
    :: CString -> CString -> Int64 -> Int64 -> Ptr (Ptr Float) -> Ptr Int64 -> IO Int64

-- Pin all buffers for the duration of the native transfer. The application
-- tag identifies model/loss semantics and the deterministic data schedule.
transfer :: FilePath -> String -> String -> Int64 -> Bank -> IO (Either String Int64)
transfer path tag spec n (Bank bs _ _ _)
    | null tag || null path || '\0' `elem` path = return (Left "invalid checkpoint path or tag")
    | otherwise = withCString path $ \file -> withCString (show tag ++ spec) $ \meta ->
        pin bs [] $ \ptrs -> withArray ptrs $ \dataPtr ->
            withArray (map (fromIntegral . S.capacity) bs) $ \sizes -> do
                r <- checkpointIO file meta n (fromIntegral (length bs)) dataPtr sizes
                return (if r < 0 then Left ("checkpoint I/O or validation failed: " ++ path) else Right r)
  where
    pin [] acc f = f (reverse acc)
    pin (b:rest) acc f = S.withPtr b (S.capacity b) $ \p -> pin rest (p:acc) f

-- | Return the number of successfully committed steps in the saved bank.
saveCheckpoint :: Session -> FilePath -> String -> IO (Either String Int64)
saveCheckpoint (Session _ _ _ _ _ state) file tag =
    withMVar state $ \(State spec n current _) -> transfer file tag spec n current

-- | Validate in the spare bank. A failed restore leaves the live bank intact.
restoreCheckpoint :: Session -> FilePath -> String -> IO (Either String Int64)
restoreCheckpoint (Session _ _ _ _ _ state) file tag =
    modifyMVar state $ \old@(State spec _ current spare) -> do
        result <- transfer file tag spec (-1) spare
        case result of
            Left _ -> return (old,result)
            Right n -> return (State spec n spare current,result)
