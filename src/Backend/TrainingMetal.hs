{-# LANGUAGE ForeignFunctionInterface #-}
-- | Prepare training kernels over the shared session arena.
module Backend.TrainingMetal (prepare, shareLiterals, withGroups) where

import qualified StorageCPU as S
import qualified Backend.OptimizerCPU as Fast
import Optimizer (Optimizer(..))
import Data.IORef
import System.Environment (lookupEnv)
import Foreign.Marshal.Array (advancePtr, withArray)
import Runtime.Plan
import Compiler.Plan (deps)
import Tensor
import Data.Int (Int64)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peekElemOff)

type P = Ptr Float
foreign import ccall "mt_training_batch" trainingBatch :: IO Int64
foreign import ccall "mt_training_width" trainingWidth :: IO Int64
foreign import ccall "mt_training_mlp_enabled" enabled :: IO Int64
foreign import ccall "mt_training_mlp" forward ::
    P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> IO ()

foreign import ccall "mt_training_matmul_group" matmulGroup ::
    Ptr P -> Ptr Int64 -> Int64 -> IO ()

-- Training schema keys start at zero. Give immutable literals distinct
-- negative keys so the two bindings can borrow the same arena slices.
shareLiterals :: Plan -> IO (Plan,[(StorageId,[Float])])
shareLiterals plan@(Plan n tasks env outputs mutable) = do
    mode <- lookupEnv "MT_TRAIN_MATMUL"
    grouped <- lookupEnv "MT_TRAIN_GROUP"
    let key i = -1-i
        bind (Plain (Node i s (Input _)),off) = (Plain (Node i s (External (key i))),off)
        bind t = t
        constants = [(key i,xs) | (Plain (Node i _ (Input xs)),_) <- tasks]
    if mode == Just "1" && grouped `elem` [Just "fused",Just "adaptive"] && null mutable
        then return (Plan n (map bind tasks) env outputs mutable,constants)
        else return (plan,[])

-- One descriptor array per session. Table indices resolve against the
-- active bank. Keep a no-op for each covered task so phase timing still
-- uses the original command counts. Never cross a host task or phase.
withGroups :: Plan -> [(Int,Int,Int)] -> S.Generated -> (S.Generated -> IO a) -> IO a
withGroups plan phases fallback action = do
    mode <- lookupEnv "MT_TRAIN_MATMUL"
    grouped <- lookupEnv "MT_TRAIN_GROUP"
    if mode == Just "1" && grouped `elem` [Just "1",Just "mixed",Just "fused",Just "adaptive"]
        then schedule grouped plan phases fallback action
        else action fallback

schedule grouped (Plan _ tasks env _ _) phases fallback action = do
    trace <- lookupEnv "MT_TRAIN_TRACE"
    case trace of
        Just "1" -> do
            putStrLn ("training.matmul_groups=" ++ show (map length groups))
            if mixed then putStrLn ("training.group_ops=" ++ show (map (map opcode) groups))
                else return ()
        _ -> return ()
    if null groups then action fallback
    else withArray (map fromIntegral (concat codes)) $ \base -> do
        let select views t dst table = case lookup (tid t) calls of
                Nothing -> fallback views t dst table
                Just (_,0) -> return (Just (return ()))
                Just (off,n) -> return (Just (matmulGroup table (advancePtr base off) (fromIntegral n)))
        action select
  where
    mixed = grouped /= Just "1"
    adaptive = grouped == Just "adaptive"
    fused = grouped == Just "fused" || adaptive
    literals = [i | (Plain (Node i _ (Input _)),_) <- tasks]
    view i = case lookup i env of
        Just v -> v
        Nothing -> error "missing matmul view"
    shared i = let View root _ _ _ = view i in root `notElem` literals
    -- The extra ops only run between products. Trimming both edges
    -- prevents CPU-only work from creating extra GPU submissions.
    opcode (Plain (Node _ _ (MatMul _ _))) = 0
    opcode (Plain (Node _ _ (Reshape _))) = 1
    opcode (Plain (Node _ _ (Sum _ _))) = 2
    opcode (Fused _ _ (B op (Load _) (Load _))) = case op of
        Add -> 5
        Sub -> 6
        Mul -> 7
        Div -> -1
    -- The left term is either A*B or A. The right term is C*D.
    opcode (Fused _ _ (B Add (B Mul (Load _) (Load _)) (B Mul (Load _) (Load _)))) | fused = 3
    opcode (Fused _ _ (B Add (Load _) (B Mul (Load _) (Load _)))) | fused = 4
    opcode _ = -1
    productTask t = opcode t == 0
    eligible t = (productTask t || (mixed && opcode t > 0))
        && length (tshape t) <= 8 && all shared (deps t)
        && case t of
            Plain (Node _ _ (Reshape a)) -> let View _ _ dims _ = view a in length dims <= 8
            _ -> True
    runs [] = []
    runs ts = let (xs,rest) = span eligible ts
                  more = runs (drop 1 rest)
                  trim = dropWhile (not . productTask)
                  middle = reverse (trim (reverse (trim xs)))
              in if length middle >= 2 then middle:more else more
    -- External commands are no-ops. Filter only within a phase, after
    -- splitting at the original boundaries used by the profiler.
    active (Plain (Node _ _ (External _))) = False
    active _ = True
    split [] _ = []
    split ((_,_,n):ps) ts = runs (filter active (take n ts)) ++ split ps (drop n ts)
    -- Count matrix MACs once per candidate group. Rejected groups keep
    -- the original CPU tasks, including any intervening expressions.
    macs (Plain (Node _ s (MatMul a _))) =
        let View _ _ dims _ = view a in toInteger (numel s) * toInteger (last dims)
    macs _ = 0
    groups = filter (\ts -> not adaptive || sum (map macs ts) >= 2097152)
                    (split phases (map fst tasks))
    encode t = case t of
        Plain (Node _ s (MatMul a b)) ->
            let View _ _ dims sa = view a
                View _ _ _ sb = view b
            in record 0 a b (last dims) s sa sb
        Plain (Node _ _ (Reshape a)) -> unaryOp a 0
        Plain (Node _ _ (Sum axis a)) -> unaryOp a axis
        Fused _ s (B _ (Load a) (Load b)) -> pair (opcode t) s a b
        Fused _ s (B Add (B Mul (Load a) (Load b)) (B Mul (Load c) (Load d))) ->
            pair 3 s a b ++ pair 7 s c d
        Fused _ s (B Add (Load a) (B Mul (Load c) (Load d))) ->
            pair 4 s a a ++ pair 7 s c d
        _ -> error "invalid training group"
      where
        record op a b k dims sa sb = [op,tid t,a,b,length dims,k] ++ dims ++ sa ++ sb
        pair op s a b =
            let steps i = let View _ _ dims st = view i in broadcastSteps s dims st
            in record op a b 0 s (steps a) (steps b)
        unaryOp a k = let View _ _ dims st = view a in record (opcode t) a a k dims st st
    codes = map (concatMap encode) groups
    offsets = scanl (+) 0 (map length codes)
    calls = concat [ (tid (head ts),(off,length ts)) : [(tid t,(0,0)) | t <- tail ts]
                   | (ts,off) <- zip groups offsets ]

-- The first projection, scalar one and hidden activation reuse one slot.
-- The biased projection is dead when the second matmul reuses its slot.
-- Match views as well as shapes so slices and transposes cannot be mistaken
-- for contiguous inputs. Leave later tasks and phase indices unchanged.
match batch width (Plan _ tasks env _ _) = case span external (map fst tasks) of
    (src,ts@(Plain (Node a aShape (MatMul x w)) :
             Fused z zShape (B Add (Load av) (Load b)) :
             Plain (Node one [] (Fill 1)) :
             Fused e eShape (U Exp (U Neg (Load z1))) :
             Fused d dShape (B Add (Load c) (Load e1)) :
             Fused h hShape (B Div (Load z2) (Load d1)) :
             Plain (Node m mShape (MatMul hv v)) :
             Fused y yShape (B Add (Load mv) (Load bias)) : _))
        | all (== [batch,width]) [aShape,zShape,eShape,dShape,hShape]
        , all (== [batch,10]) [mShape,yShape]
        , [z1,c,e1,z2,d1] == [z,one,e,z,d]
        , input src x [batch,784] [784,1], input src w [784,width] [1,784]
        , input src b [width] [1], input src v [width,10] [1,width], input src bias [10] [1]
        , alias av a [batch,width], alias hv h [batch,width], alias mv m [batch,10]
        , base a == base one, base a == base h, base z == base m
        , distinct (map base [h,m,e,d,y]) ->
            Just (map tid (take 8 ts),[x,w,b,v,bias,h,m,e,d,y])
    _ -> Nothing
  where
    external (Plain (Node _ _ (External _))) = True
    external _ = False
    base i = case lookup i env of
        Just (View _ o _ _) -> o
        Nothing -> error "missing training view"
    input src i dims steps = case lookup i env of
        Just (View r 0 s st) -> r `elem` map tid src && s == dims && st == steps
        _ -> False
    alias i root dims = case lookup i env of
        Just (View r o s st) -> r == root && o == base r && s == dims && st == strides s
        _ -> False
    distinct [] = True
    distinct (i:is) = i `notElem` is && distinct is

foreign import ccall "mt_training_backward_enabled" wantBackward :: IO Int64
foreign import ccall "mt_training_backward" backward ::
    P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> P -> IO ()

-- Match the dense cross-entropy and its AD tape. The output projections
-- become dLogits and dHidden only after their last forward consumers.
-- The scalar one starts the backward phase. Dispatch there so the combined
-- loss and gradient time is charged to backward and indices remain stable.
gradient batch width (Plan _ tasks env outputs _) [x,_,_,v,_,h,m,e,d,y] =
    case splitAt 26 (drop 8 (dropWhile isInput (map fst tasks))) of
      (ts@[Plain (Node mx mxShape (Maximum 1 y0)),
           Fused z zShape (B Sub (Load y1) (Load mx1)),
           Fused ex exShape (U Exp (Load z1)),
           Plain (Node sm smShape (Sum 1 ex1)),
           Fused ce ceShape (B Mul (Load t) (B Sub (Load z2) (U Log (Load sm1)))),
           Plain (Node row rowShape (Sum 1 ce1)),
           Plain (Node total [1] (Sum 0 flat)),
           Plain (Node n [] (Fill divisor)),
           Fused avg [1] (B Div (Load total1) (Load n1)),
           Fused loss [] (U Neg (Load avg1)),
           Plain (Node one [] (Fill 1)),
           Fused neg [] (U Neg (Load one1)),
           Fused rate [1] (B Div (Load neg1) (Load n2)),
           Plain (Node broad broadShape (Reshape rate1)),
           Fused direct directShape (B Mul (Load broad1) (Load t1)),
           Fused pos posShape (U Neg (Load direct1)),
           Plain (Node mass massShape (Sum 1 pos1)),
           Fused scale scaleShape (B Div (Load mass1) (Load sm2)),
           Fused dy dyShape (B Add (Load direct2) (B Mul (Load scale1) (Load ex2))),
           Plain (Node db2 [1,10] (Sum 0 dy1)),
           Plain (Node up upShape (MatMul dy2 w2)),
           Plain (Node dw2 dw2Shape (MatMul ht dy3)),
           Fused prod prodShape (B Mul (Load up1) (Load h1)),
           Fused dh dhShape (B Add (B Div (Load up2) (Load d1))
             (U Neg (B Mul (U Neg (B Div (Load prod1) (Load d2))) (Load e1)))),
           Plain (Node db1 db1Shape (Sum 0 dh1)),
           Plain (Node dw1 dw1Shape (MatMul xt dh2))],rest)
        | all (== [batch,1]) [mxShape,smShape,rowShape,broadShape,massShape,scaleShape]
        , all (== [batch,10]) [zShape,exShape,ceShape,directShape,posShape,dyShape]
        , all (== [batch,width]) [upShape,prodShape,dhShape]
        , dw2Shape == [width,10], db1Shape == [1,width], dw1Shape == [784,width]
        , divisor == fromIntegral batch
        , [y0,y1,mx1,z1,ex1,z2,sm1,ce1,total1,n1,one1,n2] == [y,y,mx,z,ex,z,sm,ce,total,n,one,n]
        , [t1,direct1,pos1,sm2,direct2,ex2,dy1,dy3,h1,up2,d1,prod1,d2,e1,dh1]
          == [t,direct,pos,sm,direct,ex,dy,dy2,h,up1,d,prod,d,e,dh]
        , view t t [batch,10] [10,1], t `elem` map tid (takeWhile isInput (map fst tasks))
        , view flat row [batch] [1], view avg1 avg [] [], view neg1 neg [1] [1]
        , view rate1 rate [batch] [0], view broad1 broad [batch,10] [1,0]
        , view mass1 mass [batch,1] [1,1], view scale1 scale [batch,10] [1,0]
        , view dy2 dy [batch,10] [10,1], view w2 (root v) [10,width] [width,1]
        , view ht h [width,batch] [1,width], view up1 up [batch,width] [width,1]
        , view xt (root x) [784,batch] [1,784], view dh2 dh [batch,width] [width,1]
        , offset y == offset dy, offset h == offset dh
        , let internal = filter (`notElem` [loss,dw1,db1,dw2,db2]) (map tid ts ++ [y,h,m,d,e])
        , all (\i -> root i `notElem` internal) (concatMap deps rest ++ map nodeId outputs)
        -> Just (one,map tid ts,[x,v,t,e,d,h,y,m,loss,dw1,db1,dw2,db2])
      _ -> Nothing
  where
    isInput (Plain (Node _ _ (External _))) = True
    isInput _ = False
    root i = case lookup i env of Just (View r _ _ _) -> r; _ -> error "missing root"
    offset i = case lookup i env of Just (View _ o _ _) -> o; _ -> error "missing offset"
    view i r dims steps = case lookup i env of
        Just (View a o s st) -> a == r && o == offset r && s == dims && st == steps
        _ -> False
gradient _ _ _ _ = Nothing

foreign import ccall "mt_training_optimizer_enabled" wantOptimizer :: IO Int64
foreign import ccall "mt_training_single_enabled" wantSingle :: IO Int64
foreign import ccall "mt_training_step" fullStep ::
    Ptr P -> Float -> Float -> Float -> Float -> Float -> IO Int64
foreign import ccall "mt_training_optimizer" optimizer ::
    Ptr P -> Float -> Float -> Float -> Float -> Float -> IO Int64

-- Only the direct Adam plan has these two complete banks. Capture all
-- gradients before any optimizer temporaries can reuse their slots.
updateBlock width plan@(Plan _ tasks env outputs _) phases rule [_,w,b,v,bias,_,_,_,_,_] ptrs
    | map shape outputs == []:layout
    , all (`elem` S.directRoots plan) dst
    , Fast.multiCount plan phases == 4
    , Just src <- mapM (\i -> lookup i external) [0..13]
    , mapM root [w,b,v,bias] == Just (take 4 src)
    , [(_,_,f),(_,_,g),(_,_,n)] <- phases
    , ts@(_:_) <- drop (f+g) (map fst tasks), length ts == n
    , Just (lr,b1,b2,eps,wd) <- hyper rule =
        Just (map tid ts, \table ref extra -> do
            ps <- mapM (peekElemOff table) (src ++ dst ++ drop 8 ptrs ++ extra)
            return (withArray ps $ \p -> do
                ok <- (if null extra then optimizer else fullStep) p lr b1 b2 eps wd
                writeIORef ref (ok == 1)))
  where
    sizes = [[width,784],[width],[10,width],[10]]
    layout = sizes ++ [[],[]] ++ sizes ++ sizes
    dst = map nodeId (tail outputs)
    external = [(k,i) | (Plain (Node i _ (External k)),_) <- tasks]
    root i = case lookup i env of Just (View r _ _ _) -> Just r; _ -> Nothing
    hyper (Just (Adam lr a b e)) = Just (lr,a,b,e,0)
    hyper (Just (AdamW lr a b e wd)) = Just (lr,a,b,e,wd)
    hyper _ = Nothing
updateBlock _ _ _ _ _ _ = Nothing

prepare :: Plan -> [(Int,Int,Int)] -> Maybe Optimizer -> S.Generated -> IO (S.Generated,Maybe (IO Bool))
prepare plan phases rule fallback = do
    batch <- fmap fromIntegral trainingBatch
    width <- fmap fromIntegral trainingWidth
    use <- enabled
    grad <- wantBackward
    opt <- wantOptimizer
    single <- wantSingle
    if use == 0 then return (fallback,Nothing) else case match batch width plan of
        Just (first:rest,ids) -> do
            ref <- newIORef False
            let block = if grad == 0 then Nothing else gradient batch width plan ids
                updates = case block of
                    Just (_,_,ptrs) | opt /= 0 -> updateBlock width plan phases rule ids ptrs
                    _ -> Nothing
                -- All forward/backward temporaries stay in the same arena.
                -- Submit at the first forward task and preserve phase indices.
                combined = case (block,updates) of
                    (Just (_,skip,[x,_,target,e,d,h,y,m,_,_,_,_,_]),Just (us,run))
                        | single /= 0 -> Just (rest ++ skip ++ us,run,[x,target,h,m,e,d,y])
                    _ -> Nothing
                select env t out table = case combined of
                    Just (_,run,extra) | tid t == first -> fmap Just (run table ref extra)
                    Just (skip,_,_) | tid t `elem` skip -> return (Just (return ()))
                    _ -> separate env t out table
                separate env t out table
                    | tid t == first = do
                        [x,w,b,v,bias,h,m,e,d,y] <- mapM (peekElemOff table) ids
                        return (Just (forward x w b v bias h m e d y))
                    | tid t `elem` rest = return (Just (return ()))
                    | otherwise = case block of
                        Just (start,_,ptrs) | tid t == start -> do
                            [x,v,tgt,e,d,h,y,m,l,w1,b1,w2,b2] <- mapM (peekElemOff table) ptrs
                            return (Just (backward x v tgt e d h y m l w1 b1 w2 b2))
                        Just (_,skip,_) | tid t `elem` skip -> return (Just (return ()))
                        _ -> case updates of
                            Just (start:_,run) | tid t == start -> fmap Just (run table ref [])
                            Just (skip,_) | tid t `elem` skip -> return (Just (return ()))
                            _ -> fallback env t out table
            trace <- lookupEnv "MT_TRAIN_TRACE"
            case trace of
                Just "1" -> putStrLn ("training.schedule=" ++ case (combined,updates,block) of
                    (Just _,_,_) -> "single"
                    (_,Just _,_) -> "optimizer"
                    (_,_,Just _) -> "backward"
                    _ -> "forward")
                _ -> return ()
            return (select,case updates of Just _ -> Just (readIORef ref); _ -> Nothing)
        _ -> return (fallback,Nothing)
