{-# LANGUAGE ForeignFunctionInterface #-}
module SessionCPU (Plan, compile, withSession, runSession, runSessionInto, arenaElements, kernelCount, inputSlots) where
import Tensor
import Data.Int (Int64)
import Data.List (foldl')
import Foreign.Ptr (Ptr)
import Foreign.Marshal.Array (mallocArray, withArray, pokeArray, peekArray, advancePtr)
import Foreign.Marshal.Alloc (free)
import Control.Exception (bracket)
import Control.Monad (unless)

foreign import ccall "mt_fill" cFill :: Ptr Float -> Int64 -> Float -> IO ()
foreign import ccall "mt_copy" cCopy :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> IO ()
foreign import ccall "mt_fuse" cFuse :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Ptr Float -> IO ()
foreign import ccall "mt_reduce" cReduce :: Ptr Float -> Ptr Float -> Int64 -> Int64 -> Ptr Int64 -> Ptr Int64 -> Int64 -> Int64 -> Int64 -> IO ()
foreign import ccall "mt_matmul_strided" cMatmul :: Ptr Float -> Ptr Float -> Ptr Float -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> Int64 -> IO ()

data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr
data Task = Plain Node | Fused NodeId Shape Expr
data View = View NodeId Int Shape [Int] deriving (Show)
data Plan = Plan Int [(Task,Int)] [(NodeId,View)] Tensor
data Session = Session Plan (Ptr Float) (Ptr Float) [IO ()]
arenaElements (Plan n _ _ _) = n
kernelCount (Plan _ ts _ _) = length [() | (t,_) <- ts, case t of Plain (Node _ _ (Input _)) -> False; _ -> True]
inputSlots (Plan _ ts _ _) = [(tid t,tshape t) | (t,_) <- ts, Plain (Node _ _ (Input _)) <- [t]]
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
        -- Resolve aliases before liveness: every reader extends the root lifetime.
        layout env t = case t of
            Plain (Node _ s (Permute axes a)) -> let View r _ _ st = get a env in Just (View r 0 s (map (st !!) axes))
            Plain (Node _ s (Expand a)) -> let View r _ old st = get a env in Just (View r 0 s (broadcastSteps s old st))
            Plain (Node _ s (Reshape a)) -> let View r _ old st = get a env in if st == strides old then Just (View r 0 s (strides s)) else Nothing
            _ -> Nothing
        logical = foldl' (\env t -> (tid t,case layout env t of Just v -> v; Nothing -> View (tid t) 0 (tshape t) (strides (tshape t))):env) [] tasks
        root a = let View r _ _ _ = get a logical in r
        lastUse a = maximum (0:[j | (j,t) <- zip [1..] tasks, a `elem` map root (deps t)] ++ [length tasks+1 | a == root (nodeId out)])
        alloc (total,slots,placed,env) (j,t) =
            let View r _ s st = get (tid t) logical in
            if r /= tid t then let View _ o _ _ = get r env in (total,slots,placed,(tid t,View r o s st):env)
            else let n=numel s; available=[(o,c) | (o,c,end) <- slots, end < j, c >= n]
                     (o,c,newTotal) = case available of (p,q):_ -> (p,q,total); [] -> (total,n,total+n)
                     slots'=(o,c,lastUse r):filter (\(p,_,_) -> p/=o) slots
                 in (newTotal,slots',(t,o):placed,(r,View r o s st):env)
        bound=sum [toInteger (numel (tshape t)) | t <- tasks]
    if bound > toInteger (maxBound :: Int) `div` 4 then Left "arena overflow" else
        let (n,_,ts,env)=foldl' alloc (0,[],[],[]) (zip [1..] tasks)
        in Right (Plan n (reverse ts) env out)

broadcastSteps target source st = let pad=length target-length source in replicate pad 0 ++ zipWith (\d k -> if d==1 then 0 else k) source st
withInts xs = withArray (map i64 xs)
encode env s e = case e of
    Load a -> let View _ o sh st=get a env in [0,o] ++ broadcastSteps s sh st
    U u a -> encode env s a ++ instr (case u of Neg->1; Exp->2; Log->3; Sqrt->4)
    B b a c -> encode env s a ++ encode env s c ++ instr (case b of Add->5; Sub->6; Mul->7; Div->8)
  where instr k = k:replicate (length s+1) 0

-- Scoped session: descriptors, scratch and arena are allocated once.
-- Do not escape the callback or use concurrently.
withSession :: Plan -> (Session -> IO a) -> IO a
withSession plan@(Plan n ts env out) action = bracket (mallocArray n) free $ \arena ->
    bracket (mallocArray (numel (shape out))) free $ \result ->
    prepare arena ts [] $ \commands -> action (Session plan arena result commands)
  where
    prepare _ [] acc k = k (reverse acc)
    prepare arena ((t,o):rest) acc k =
      let p=advancePtr arena o; s=tshape t; count=i64 (numel s); rank=i64 (length s)
          ptr a=let View _ off _ _=get a env in advancePtr arena off
          sh a=let View _ _ dims _=get a env in dims
          steps a=let View _ _ _ st=get a env in st
          next cmd=prepare arena rest (cmd:acc) k
          copy a=withInts (sh a) $ \ds -> withInts (steps a) $ \ss -> next (cCopy p (ptr a) count (i64 (length (sh a))) ds ss)
          reduce a axis mx=withInts s $ \ds -> withInts (steps a) $ \ss -> next (cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx)
      in case t of
        Fused _ _ e -> let code=encode env s e; len=length code `div` (length s+2) in
            withInts s $ \ds -> withInts code $ \cs -> bracket (mallocArray len) free $ \stack -> next (cFuse p arena count rank ds cs (i64 len) stack)
        Plain (Node _ _ op) -> case op of
            Input _ -> next (return ())
            Fill x -> next (cFill p count x)
            Reshape a -> copy a
            Sum axis a -> reduce a axis 0
            Maximum axis a -> reduce a axis 1
            MatMul a b -> let [ar,ac]=steps a; [br,bc]=steps b in next (cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1)) (i64 ar) (i64 ac) (i64 br) (i64 bc))
            _ -> error "unexpected task"

-- Inputs are copied at their scheduled position: slots may overlap earlier temporaries.
-- Overrides are optional; omitted slots use the original graph values.
runSessionInto :: Session -> [(NodeId,[Float])] -> Ptr Float -> IO ()
runSessionInto (Session plan@(Plan _ ts env out) arena _ commands) overrides dst = do
    let slots=inputSlots plan; ids=map fst overrides
    unless (all (\(i,xs) -> case lookup i slots of Just s -> length xs == numel s; Nothing -> False) overrides && all (\i -> length (filter (==i) ids)==1) ids) (error "invalid input overrides")
    sequence_ [case t of Plain (Node i _ (Input xs)) -> pokeArray (advancePtr arena o) (case lookup i overrides of Just ys -> ys; Nothing -> xs); _ -> cmd | ((t,o),cmd) <- zip ts commands]
    let View _ o s st=get (nodeId out) env
    withInts s $ \ds -> withInts st $ \ss -> cCopy dst (advancePtr arena o) (i64 (numel s)) (i64 (length s)) ds ss
runSession :: Session -> [(NodeId,[Float])] -> IO [Float]
runSession session@(Session (Plan _ _ _ out) _ result _) overrides = do
    runSessionInto session overrides result
    peekArray (numel (shape out)) result
