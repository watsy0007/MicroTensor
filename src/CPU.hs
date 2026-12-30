module CPU (runCPU, runCPUMany, traceCPU, Program, prepareUnary, prepareArena, inputShape, outputShape, arenaElements, runUnary) where

import Tensor
import qualified NodeIndex as I
import Runtime.Backend (runChecked)
import Runtime.Memory (LiveRange(..), planWorkspace)
import Runtime.Storage (validFloatCapacity)
import Data.List (groupBy, sort)
import Foreign.Ptr (Ptr)
import Foreign.Marshal.Array (mallocArray, advancePtr)
import Foreign.Marshal.Alloc (free)
import Foreign.Storable (peekElemOff, pokeElemOff)
import Control.Exception (bracket, mask_)
import Data.IORef (newIORef, readIORef, writeIORef, modifyIORef')
import Mhs.MutArr (MutIOArr, newMutIOArr, unsafeReadMutIOArr, unsafeWriteMutIOArr)

-- Borrow view. All allocations owned by the enclosing execution scope.
data Layout a = View a Shape [Int] Int
type View = Layout (Ptr Float)

-- runGraphMany validates dense IDs and strictly earlier operands. Program
-- only replaces the input payload. This table is private to one execution.
type Env = MutIOArr View
strides :: Shape -> [Int]
strides s = tail (scanr (*) 1 s)
indices :: Shape -> Int -> [Int]
indices s i = zipWith (\d st -> (i `div` st) `mod` d) s (strides s)
readAt :: View -> [Int] -> IO Float
readAt (View p _ st off) ix = peekElemOff p (off + sum (zipWith (*) st ix))
readFlat :: View -> Int -> IO Float
readFlat v@(View _ s _ _) i = readAt v (indices s i)
expandView :: Shape -> Layout a -> Layout a
expandView target (View p s st off) = View p target new off where
    pad = length target - length s
    dims = replicate pad 1 ++ s
    steps = replicate pad 0 ++ st
    new = zipWith (\d k -> if d == 1 then 0 else k) dims steps

-- Apply identical alias rules to symbolic roots and runtime pointers.
alias :: Shape -> Op -> Layout a -> Maybe (Layout a)
alias s (Permute axes _) (View p _ st off) = Just (View p s (map (st !!) axes) off)
alias s (Expand _) v = Just (expandView s v)
alias s (Reshape _) (View p old st off)
    | st == strides old = Just (View p s (strides s) off)
alias _ _ _ = Nothing

loop :: Int -> (Int -> IO ()) -> IO ()
loop n f = go 0 where
    go i    
        | i >= n = return ()
        | otherwise = f i >> go (i+1)
foldIO :: Int -> (Float -> Int -> IO Float) -> Float -> IO Float
foldIO n f = go 0 where
    go i acc
        | i >= n = return acc
        | otherwise = do x <- f acc i; x `seq` go (i + 1) x

un :: Unary -> Float -> Float
un Neg = negate
un Exp = exp
un Log = log
un Sqrt = sqrt

bin :: Binary -> Float -> Float -> Float
bin Add = (+)
bin Sub = (-)
bin Mul = (*)
bin Div = (/)

-- Default reference backend uses one allocation per materialized node.
runCPU :: Graph Tensor -> IO (Either String [Float])
runCPU g = do
    result <- runCPUMany (fmap (:[]) g)
    return (single result)

single :: Either String [[Float]] -> Either String [Float]
single (Left e) = Left e
single (Right [xs]) = Right xs
single _ = Left "invalid output"

-- The first node is a private input slot. Keep only its id and shape,
-- never the placeholder value. No CSE or constant folding before binding.
data Program = Program NodeId Shape [Node] Tensor (Maybe Arena)
data Arena = Arena Int [(NodeId,Int,Int)]

inputShape, outputShape :: Program -> Shape
inputShape (Program _ s _ _ _) = s
outputShape (Program _ _ _ out _) = shape out

arenaElements :: Program -> Maybe Int
arenaElements (Program _ _ _ _ layout) = case layout of
    Just (Arena n _) -> Just n
    Nothing -> Nothing

-- The validated graph is in emission order. All consumers, including
-- exported views, extend the lifetime of the underlying allocation.
planArena :: Tensor -> [Node] -> Either String Arena
planArena out ns = do
    let layouts = I.index [(i,layout i s op) | Node i s op <- ns]
        get i = case I.findIndex i layouts of
            Just v -> v
            Nothing -> error "missing validated layout"
        layout i s op = case opRefs op of
            [a] -> maybe fresh id (alias s op (get a))
            _ -> fresh
          where fresh = View i s (strides s) 0
        root i = case get i of View r _ _ _ -> r
        uses = (root (nodeId out),length ns) :
               [(root a,i) | Node i _ op <- ns, a <- opRefs op]
        ends = I.index (map last (groupBy (\a b -> fst a == fst b) (sort uses)))
        ranges = [(LiveRange i i (maybe i id (I.findIndex i ends)),numel s)
                 | Node i s _ <- ns, root i == i]
    (capacity,placed) <- planWorkspace ranges
    let slots = [(i,n,off) | ((LiveRange _ _ _,n),(i,off)) <- zip ranges placed]
        fits (LiveRange i _ _,_) (j,n,off) = i == j && off >= 0 && n <= capacity-off
    if validFloatCapacity (toInteger capacity) && length ranges == length placed
       && and (zipWith fits ranges slots)
        then Right (Arena capacity slots)
        else Left "invalid CPU arena capacity or offset"


prepareUnary :: Shape -> (Tensor -> Graph Tensor) -> Either String Program
prepareUnary = prepare False

prepareArena :: Shape -> (Tensor -> Graph Tensor) -> Either String Program
prepareArena = prepare True

prepare :: Bool -> Shape -> (Tensor -> Graph Tensor) -> Either String Program
prepare arena dims f = do
    (out,ns) <- runGraph (fill dims 0 >>= f)
    case ns of
        Node i s (Fill _):rest -> do
            layout <- if arena then fmap Just (planArena out ns) else return Nothing
            return (Program i s rest out layout)
        _ -> Left "missing input slot"

-- Only the input payload changes. Keep the validated topology immutable.
runUnary :: Program -> [Float] -> IO (Either String [Float])
runUnary (Program i s rest out layout) xs = runChecked (numel s) xs $
    fmap single (case layout of
        Nothing -> execute ns [out]
        Just plan -> executeArena plan ns out)
  where ns = Node i s (Input xs):rest

-- One private FP32 allocation per run. Consume placements in emission order.
executeArena :: Arena -> [Node] -> Tensor -> IO (Either String [[Float]])
executeArena (Arena capacity slots) ns out =
    bracket (mallocArray capacity) free $ \base -> do
        pending <- newIORef slots
        let alloc i n = do
                xs <- readIORef pending
                case xs of
                    (j,m,off):rest | i == j && n == m -> do
                        writeIORef pending rest
                        return (advancePtr base off)
                    _ -> error "CPU arena materialization mismatch"
        env <- newMutIOArr (length ns) (error "uninitialized CPU view")
        result <- walk alloc ns env [out]
        rest <- readIORef pending
        if null rest then return result else return (Left "unused CPU arena slots")

-- Read all requested views before leaving the allocation brackets.
runCPUMany :: Graph [Tensor] -> IO (Either String [[Float]])
runCPUMany g = case runGraphMany g of
    Left e -> return (Left e)
    Right (outs, ns) -> execute ns outs

-- Each nested catch consumes a native stack frame in MicroHs. Own all
-- materialized buffers in one execution scope, including aliased views.
execute :: [Node] -> [Tensor] -> IO (Either String [[Float]])
execute ns outs = withBuffers $ \alloc -> do
    env <- newMutIOArr (length ns) (error "uninitialized CPU view")
    walk (\_ -> alloc) ns env outs

-- Diagnostics only. Record successful materializations, never borrowed views.
-- Counts are Float elements. No pointers or mutable state escape the run.
traceCPU :: Graph [Tensor] -> IO (Either String ([[Float]],[Tensor],[Node],[(NodeId,Int)]))
traceCPU g = case runGraphMany g of
    Left e -> return (Left e)
    Right (outs,ns) -> withBuffers $ \alloc -> do
        logRef <- newIORef []
        let record i n = do
                p <- alloc n
                modifyIORef' logRef ((i,n):)
                return p
        env <- newMutIOArr (length ns) (error "uninitialized CPU view")
        result <- walk record ns env outs
        events <- readIORef logRef
        return (fmap (\ys -> (ys,outs,ns,reverse events)) result)

withBuffers :: ((Int -> IO (Ptr Float)) -> IO a) -> IO a
withBuffers action = bracket (newIORef []) release $ \owned -> do
    let alloc n = mask_ $ do
            p <- mallocArray n
            modifyIORef' owned (p:)
            return p
    action alloc
  where
    release owned = readIORef owned >>= mapM_ free

walk :: (NodeId -> Int -> IO (Ptr Float)) -> [Node] -> Env -> [Tensor] -> IO (Either String [[Float]])
walk _ [] env outs = fmap Right (mapM readOutput outs)
    where
        readOutput t = unsafeReadMutIOArr env (nodeId t) >>= readView
        readView v@(View _ s _ _) = collect v 0 (numel s) []
        collect v i n acc 
            | i == n    = return (reverse acc)
            | otherwise = do x <- readFlat v i; x `seq` collect v (i+1) n (x:acc)

walk alloc (Node i s op:rest) env out = case op of
        Permute _ a -> view a
        Expand a -> view a
        Reshape a -> view a
        Input xs -> allocate $ \p -> writeList p 0 xs
        Fill x -> materialize (\_ -> return x)
        Unary u a -> do
            v <- get a
            materialize (\j -> fmap (un u) (readFlat v j))
        Binary b a c -> do
            va <- fmap (expandView s) (get a)
            vc <- fmap (expandView s) (get c)
            materialize $ \j -> do x <- readFlat va j; y <- readFlat vc j; return (bin b x y)
        Sum axis a -> reduction axis a (+) 0
        Maximum axis a -> reduction axis a max (negate (1/0))
        MatMul a b -> do
            va@(View _ sa _ _) <- get a
            vb <- get b
            let k = last sa
                n = last s
                m = last (init s)
            materialize $ \j -> do
                let row = j `div` n
                    batch = indices (init (init s)) (row `div` m)
                    r = row `mod` m
                    c = j `mod` n
                foldIO k (\acc t -> do
                    x <- readAt va (batch ++ [r,t])
                    y <- readAt vb (batch ++ [t,c])
                    return (acc + x*y)) 0
        GatherRows a ids -> do
            table@(View _ [rows,w] _ _) <- get a
            withRows rows ids $ \ix -> allocate $ \p ->
                mapM_ (\(i,r) -> loop w $ \j ->
                    readAt table [r,j] >>= pokeElemOff p (i*w+j)) (zip [0..] ix)
        ScatterRows rows a ids -> do
            values <- get a
            let w = last s
            withRows rows ids $ \ix -> allocate $ \p -> do
                loop (numel s) (\j -> pokeElemOff p j 0)
                mapM_ (\(i,r) -> loop w $ \j -> do
                    x <- readAt values [i,j]
                    old <- peekElemOff p (r*w+j)
                    pokeElemOff p (r*w+j) (old+x)) (zip [0..] ix)
    where
        withRows rows ids f = do
            v@(View _ dims _ _) <- get ids
            xs <- mapM (readFlat v) [0..numel dims-1]
            let valid x = x >= 0 && x < fromIntegral rows && fromIntegral (truncate x :: Int) == x
            if all valid xs then f (map truncate xs) else return (Left "invalid embedding ID")
        get = unsafeReadMutIOArr env
        view a = do
            v <- get a
            case alias s op v of
                Just w -> next w
                Nothing -> materialize (readFlat v)
        next v = unsafeWriteMutIOArr env i v >> walk alloc rest env out
        allocate f = do
            p <- alloc i (numel s)
            f p
            next (View p s (strides s) 0)
        materialize f = allocate $ \p -> loop (numel s) $ \j -> f j >>= pokeElemOff p j
        writeList _ _ [] = return ()
        writeList p j (x:xs) = pokeElemOff p j x >> writeList p (j+1) xs
        reduction axis a combine initial = do
            v@(View _ old _ _) <- get a
            materialize $ \j -> let ix = indices s j in
                foldIO (old !! axis) (\acc t -> do
                    x <- readAt v (take axis ix ++ [t] ++ drop (axis+1) ix)
                    return (combine acc x)) initial
