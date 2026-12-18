{-# LANGUAGE ForeignFunctionInterface #-}
module FastCPU (Plan, compile, runPlan, runFast, arenaElements, kernelCount) where
import Tensor
import Data.Int (Int64)
import Data.List (foldl')
import Foreign.Ptr (Ptr)
import Foreign.Marshal.Array (mallocArray, withArray, pokeArray, peekArray, advancePtr)
import Foreign.Marshal.Alloc (free)
import Control.Exception (bracket)

foreign import ccall "mt_fill" cFill :: Ptr Float -> Int64 -> Float -> IO ()
foreign import ccall "mt_copy" cCopy :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO ()
foreign import ccall "mt_fuse" cFuse :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_reduce" cReduce :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Int64 -> Int64 -> IO ()
foreign import ccall "mt_matmul" cMatmul :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> IO ()

data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data Task = Plain Node | Fused NodeId Shape Expr
data Plan = Plan Int [(Task,Int)] [(NodeId,(Int,Shape))] Tensor
arenaElements (Plan n _ _ _) = n
kernelCount (Plan _ ts _ _) = length ts
strides s = tail (scanr (*) 1 s)
i64 :: Int -> Int64
i64 = fromIntegral
refs op = case op of
    Input _ -> []; Fill _ -> []; Unary _ a -> [a]; Binary _ a b -> [a,b]
    Reshape a -> [a]; Permute _ a -> [a]; Expand a -> [a]
    Sum _ a -> [a]; Maximum _ a -> [a]; MatMul a b -> [a,b]
leaves (Load a) = [a]
leaves (U _ a) = leaves a
leaves (B _ a b) = leaves a ++ leaves b
tid (Plain (Node i _ _)) = i
tid (Fused i _ _) = i
tshape (Plain (Node _ s _)) = s
tshape (Fused _ s _) = s
deps (Plain (Node _ _ op)) = refs op
deps (Fused _ _ e) = leaves e
get i xs = case lookup i xs of Just x -> x; Nothing -> error "invalid plan reference"
-- Fuse only single-consumer elementwise nodes; cap expression size to bound interpreter overhead.
compile :: Graph Tensor -> Either String Plan
compile g = do
    (out,ns) <- runGraph g
    let table = [(i,(s,op)) | Node i s op <- ns]
        uses a = length [() | Node _ _ op <- ns, b <- refs op, a == b] + if a == nodeId out then 1 else 0
        expr depth a = case get a table of
            (_,Unary u b) | depth > 0 && uses a == 1 -> U u (expr (depth-1) b)
            (_,Binary b x y) | depth > 0 && uses a == 1 -> B b (expr (depth-1) x) (expr (depth-1) y)
            _ -> Load a
        task n@(Node i s op) = case op of
            Unary u a -> Fused i s (U u (expr 4 a))
            Binary b a c -> Fused i s (B b (expr 4 a) (expr 4 c))
            _ -> Plain n
        -- Reverse reachability removes inlined and dead nodes.
        (_,tasks) = foldl' (\(needed,ts) n@(Node i _ _) -> if i `elem` needed then let t=task n in (deps t ++ needed,t:ts) else (needed,ts)) ([nodeId out],[]) (reverse ns)
        lastUse a = maximum (0:[j | (j,t) <- zip [1..] tasks, a `elem` deps t] ++ [length tasks+1 | a == nodeId out])
        -- Reuse whole slots only after their last reader; never overwrite current inputs.
        alloc (total,slots,placed,env) (j,t) =
            let n=numel (tshape t); available=[(o,c) | (o,c,end) <- slots, end < j, c >= n]
                (o,c,newTotal) = case available of (p,q):_ -> (p,q,total); [] -> (total,n,total+n)
                slots'=(o,c,lastUse (tid t)):filter (\(p,_,_) -> p/=o) slots
            in (newTotal,slots',(t,o):placed,(tid t,(o,tshape t)):env)
        -- Integer bound check before Int arena arithmetic.
        bound=sum [toInteger (numel (tshape t)) | t <- tasks]
    if bound > toInteger (maxBound :: Int) `div` 4 then Left "arena overflow" else
        let (n,_,ts,env)=foldl' alloc (0,[],[],[]) (zip [1..] tasks)
        in Right (Plan n (reverse ts) env out)

broadcastStrides target source = let pad=length target-length source in replicate pad 0 ++ zipWith (\d st -> if d==1 then 0 else st) source (strides source)
withInts xs = withArray (map i64 xs)
encode env s e = case e of
    Load a -> let (o,sh)=get a env in [0,o] ++ broadcastStrides s sh
    U u a -> encode env s a ++ instr (case u of Neg->1; Exp->2; Log->3; Sqrt->4)
    B b a c -> encode env s a ++ encode env s c ++ instr (case b of Add->5; Sub->6; Mul->7; Div->8)
  where instr k = k:replicate (length s+1) 0
runPlan :: Plan -> IO [Float]
runPlan (Plan n ts env out) = bracket (mallocArray n) free $ \arena -> do
    mapM_ (execute arena) ts
    let (o,s)=get (nodeId out) env
    peekArray (numel s) (advancePtr arena o)
  where
    execute arena (t,o) =
      let p = advancePtr arena o
          s = tshape t
          count = i64 (numel s)
          rank = i64 (length s)
          ptr a = advancePtr arena (fst (get a env))
          sh a = snd (get a env)
          copy a st = withInts s $ \ds -> withInts st $ \ss -> cCopy p (ptr a) count rank ds ss
          reduce a axis mx = withInts s $ \ds -> withInts (strides (sh a)) $ \ss -> cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx
      in case t of
        Fused _ _ e -> let code=encode env s e; len=length code `div` (length s+2) in
            withInts s $ \ds -> withInts code $ \cs -> bracket (mallocArray len) free $ \stack -> cFuse p arena count rank ds cs (i64 len) stack
        Plain (Node _ _ op) -> case op of
            Input xs -> pokeArray p xs
            Fill x -> cFill p count x
            Reshape a -> copy a (strides s)
            Permute axes a -> copy a (map (strides (sh a) !!) axes)
            Expand a -> copy a (broadcastStrides s (sh a))
            Sum axis a -> reduce a axis 0
            Maximum axis a -> reduce a axis 1
            MatMul a b -> cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1))
            _ -> error "unexpected unfused operation"
runFast :: Graph Tensor -> IO (Either String [Float])
runFast g = case compile g of Left e -> return (Left e); Right p -> fmap Right (runPlan p)
