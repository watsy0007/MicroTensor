module CPU (runCPU, runCPUMany, traceCPU, Program, prepareUnary, runUnary) where

import Tensor
import Foreign.Ptr (Ptr)
import Foreign.Marshal.Array (mallocArray)
import Foreign.Marshal.Alloc (free)
import Foreign.Storable (peekElemOff, pokeElemOff)
import Control.Exception (bracket, mask_)
import Data.IORef (newIORef, readIORef, modifyIORef')
import Mhs.MutArr (MutIOArr, newMutIOArr, unsafeReadMutIOArr, unsafeWriteMutIOArr)

-- Borrow view. All allocations owned by the enclosing execution scope.
data View = View (Ptr Float) Shape [Int] Int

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
expandView :: Shape -> View -> View
expandView target (View p s st off) = View p target new off where
    pad = length target - length s
    dims = replicate pad 1 ++ s
    steps = replicate pad 0 ++ st
    new = zipWith (\d k -> if d == 1 then 0 else k) dims steps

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

-- Reference backend deliberately uses one allocation per materialized node.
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
data Program = Program NodeId Shape [Node] Tensor

prepareUnary :: Shape -> (Tensor -> Graph Tensor) -> Either String Program
prepareUnary dims f = do
    (out,ns) <- runGraph (fill dims 0 >>= f)
    case ns of
        Node i s (Fill _):rest -> Right (Program i s rest out)
        _ -> Left "missing input slot"

-- Only the input payload changes. Keep the validated topology immutable.
runUnary :: Program -> [Float] -> IO (Either String [Float])
runUnary (Program i s rest out) xs
    | length xs /= numel s = return (Left "compiled input size mismatch")
    | otherwise = fmap single (execute (Node i s (Input xs):rest) [out])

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
        Permute axes a -> do
            View p _ st off <- get a
            next (View p s (map (st !!) axes) off)
        Expand a -> get a >>= next . expandView s
        Reshape a -> do
            v@(View p old st off) <- get a
            if st == strides old then next (View p s (strides s) off)
            else materialize (readFlat v)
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
            let k = sa !! 1
            materialize $ \j -> let row = j `div` (s !! 1); col = j `mod` (s !! 1) in
                foldIO k (\acc t -> do x <- readAt va [row, t]; y <- readAt vb [t, col]; return (acc + x*y)) 0
    where
        get = unsafeReadMutIOArr env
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
