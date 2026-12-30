-- | Explicit, shape-checked tensor DAG. Node IDs are graph-local; shapes describe logical dimensions, not physical storage.
module Tensor (Shape, NodeId, StorageId, Unary(..), Binary(..), Op(..), Node(..), Tensor, graphTape, graphSize, runMarkedGraph, cseGraph, cseGraphIds, opRefs, Graph,
    prefixScores, prefixSoftmax, prefixValues, shape, nodeId, runGraph, runGraphMany, runStorageGraph, runStorageGraphMany, validateGraph, numel, validShape, input, external, slice,
    fill, scalar, broadcastShape, unary, binary, add, sub, mul, divide, expT, logT, sqrtT, neg,
    reshape, permute, transpose, expand, sumAlong, maxAlong, shiftMaximum, meanAlong, matmul, batchMatmul, embedding, scatterRows, linearProjection, failGraph, check) where

import qualified NodeIndex as I
import Data.List (foldl')

type Shape = [Int]
type NodeId = Int
type StorageId = Int

data Unary = Neg | Exp | Log | Sqrt deriving (Eq, Show)
data Binary = Add | Sub | Mul | Div deriving (Eq, Show)
data Op = External StorageId | Slice Int Int NodeId | Input [Float] | Fill Float | Unary Unary NodeId
        | Binary Binary NodeId NodeId | Reshape NodeId
        | Permute [Int] NodeId | Expand NodeId
        | PrefixScores NodeId NodeId NodeId | PrefixSoftmax NodeId NodeId | PrefixValues NodeId NodeId NodeId
        | Sum Int NodeId | Maximum Int NodeId | ShiftMaximum Int NodeId | MatMul NodeId NodeId
        | GatherRows NodeId NodeId | ScatterRows Int NodeId NodeId
        deriving (Eq, Show)
data Node = Node NodeId Shape Op deriving (Show)
-- Only Live handles are operands. Runners and CSE expose frozen descriptors.
-- Keep the original constructor name for printed output descriptors.
data Tensor = Live NodeId Shape | Tensor NodeId Shape deriving (Eq, Show)
shape :: Tensor -> Shape
shape (Live _ s) = s
shape (Tensor _ s) = s
nodeId :: Tensor -> NodeId
nodeId (Live i _) = i
nodeId (Tensor i _) = i

-- Explicit graph builder: sharing is explicit through Tensor handles.
newtype Graph a = Graph (Int -> [Node] -> Either String (a, Int, [Node]))
instance Functor Graph where
    fmap f m = m >>= return . f
instance Applicative Graph where
    pure x = Graph $ \i ns -> Right (x,i,ns)
    mf <*> mx = do f <- mf; x <- mx; return (f x)
instance Monad Graph where
    Graph f >>= k = Graph $ \i ns -> case f i ns of
        Left e -> Left e
        Right (x,j,ms) -> case k x of Graph g -> g j ms

failGraph :: String -> Graph a
failGraph e = Graph $ \_ _ -> Left e
check :: Bool -> String -> Graph ()
check True _ = return ()
check False e = failGraph e

runGraph :: Graph Tensor -> Either String (Tensor,[Node])
runGraph g = do
    (ts,ns) <- runGraphMany (fmap (:[]) g)
    case ts of [t] -> Right (t,ns); _ -> Left "invalid output"

runGraphMany :: Graph [Tensor] -> Either String ([Tensor],[Node])
runGraphMany g = do
    result@(_,ns) <- runStorageGraphMany g
    if any unsupported ns then Left "external/slice requires StorageCPU" else Right result
  where unsupported (Node _ _ (External _)) = True
        unsupported (Node _ _ (Slice _ _ _)) = True
        unsupported (Node _ _ (PrefixScores _ _ _)) = True
        unsupported (Node _ _ (PrefixSoftmax _ _)) = True
        unsupported (Node _ _ (PrefixValues _ _ _)) = True
        unsupported _ = False

runStorageGraph :: Graph Tensor -> Either String (Tensor,[Node])
runStorageGraph g = do
    (ts,ns) <- runStorageGraphMany (fmap (:[]) g)
    case ts of [t] -> Right (t,ns); _ -> Left "invalid output"

runStorageGraphMany :: Graph [Tensor] -> Either String ([Tensor],[Node])
runStorageGraphMany g = do
    (ts,ns,_) <- runMarkedGraph (fmap (\ts -> (ts,[])) g)
    return (ts,ns)

-- Record exclusive phase boundaries without emitting marker nodes or
-- making any intermediate value an output of the execution plan.
graphSize :: Graph Int
graphSize = Graph $ \i ns -> Right (i,i,ns)

runMarkedGraph :: Graph ([Tensor],[Int]) -> Either String ([Tensor],[Node],[Int])
runMarkedGraph (Graph f) = case f 0 [] of
    Left e -> Left e
    Right ((ts,marks),_,ns) -> do
        -- A softmax shift is constant only for AD. Keep the original
        -- forward graph and backend ABI after all reverse passes.
        let freeze (Node j s (ShiftMaximum ax a)) = Node j s (Maximum ax a)
            freeze n = n
            nodes = map freeze (reverse ns)
        if null ts then Left "empty outputs" else mapM_ requireLive ts
        validateMany ts nodes
        Right (map (\t -> Tensor (nodeId t) (shape t)) ts,nodes,marks)

requireLive :: Tensor -> Either String ()
requireLive (Live _ _) = Right ()
requireLive _ = Left "tensor belongs to a completed graph"

emitFrom :: [Tensor] -> Shape -> Op -> Graph Tensor
emitFrom args s op = case mapM_ requireLive args of
    Left e -> failGraph e
    Right () -> emit s op

-- Bound FP32 byte size before conversion to machine Int.
numel :: Shape -> Int
numel = product
validShape :: Shape -> Bool
validShape s = all (>0) s && product (map toInteger s) <= toInteger (maxBound :: Int) `div` 4
emit :: Shape -> Op -> Graph Tensor
emit s op = do
    check (validShape s) "invalid or overflowing shape (zero dimensions unsupported)"
    Graph $ \i ns -> Right (Live i s,i+1,Node i s op:ns)

input :: Shape -> [Float] -> Graph Tensor
input s xs = do
    check (validShape s && length xs == numel s) "input size mismatch"
    emit s (Input xs)
fill :: Shape -> Float -> Graph Tensor
fill s x = emit s (Fill x)
scalar :: Float -> Graph Tensor
scalar = fill []

-- Right-align dimensions; missing leading axes behave as size one.
broadcastShape :: Shape -> Shape -> Either String Shape
broadcastShape a b = fmap reverse (go (reverse a) (reverse b)) where
    go [] ys = Right ys
    go xs [] = Right xs
    go (x:xs) (y:ys)
        | x == y || x == 1 || y == 1 = fmap (max x y :) (go xs ys)
        | otherwise = Left "incompatible broadcast shapes"

unary :: Unary -> Tensor -> Graph Tensor
unary op x = emitFrom [x] (shape x) (Unary op (nodeId x))
binary :: Binary -> Tensor -> Tensor -> Graph Tensor
binary op a b = case broadcastShape (shape a) (shape b) of
    Left e -> failGraph e
    Right s -> emitFrom [a,b] s (Binary op (nodeId a) (nodeId b))
add, sub, mul, divide :: Tensor -> Tensor -> Graph Tensor
add = binary Add
sub = binary Sub
mul = binary Mul
divide = binary Div
expT, logT, sqrtT, neg :: Tensor -> Graph Tensor
expT = unary Exp
logT = unary Log
sqrtT = unary Sqrt
neg = unary Neg

reshape :: Shape -> Tensor -> Graph Tensor
reshape s x = do
    check (validShape s && numel s == numel (shape x)) "reshape size mismatch"
    emitFrom [x] s (Reshape (nodeId x))
permute :: [Int] -> Tensor -> Graph Tensor
permute axes x = do
    let s = shape x; r = length s
    check (length axes == r && all (`elem` axes) [0..r-1]) "invalid permutation"
    emitFrom [x] (map (s !!) axes) (Permute axes (nodeId x))
transpose :: Tensor -> Graph Tensor
transpose x = do
    check (length (shape x) == 2) "transpose requires rank 2"
    permute [1,0] x
expand :: Shape -> Tensor -> Graph Tensor
expand s x = case broadcastShape s (shape x) of
    Right t | t == s -> emitFrom [x] s (Expand (nodeId x))
    _ -> failGraph "invalid expand"

-- Negative axes count from the end; reduction retains a size-one axis.
reduce :: (Int -> NodeId -> Op) -> Int -> Tensor -> Graph Tensor
reduce op axis x = do
    let s = shape x; r = length s; a = if axis < 0 then r+axis else axis
    check (a >= 0 && a < r) "invalid reduction axis"
    emitFrom [x] (take a s ++ [1] ++ drop (a+1) s) (op a (nodeId x))
sumAlong, maxAlong, shiftMaximum :: Int -> Tensor -> Graph Tensor
sumAlong = reduce Sum
maxAlong = reduce Maximum
shiftMaximum = reduce ShiftMaximum
meanAlong :: Int -> Tensor -> Graph Tensor
meanAlong axis x = do
    y <- sumAlong axis x
    let s = shape x; a = if axis < 0 then length s+axis else axis
    n <- scalar (fromIntegral (s !! a))
    divide y n
-- Rank-2 contraction: [rows,inner] x [inner,columns] -> [rows,columns].
matmul :: Tensor -> Tensor -> Graph Tensor
matmul a b = case (shape a,shape b) of
    ([m,k],[l,n]) | k == l -> emitFrom [a,b] [m,n] (MatMul (nodeId a) (nodeId b))
    _ -> failGraph "matmul requires compatible rank-2 tensors"

productShape :: Shape -> Shape -> Either String Shape
productShape x y = case (reverse x,reverse y) of
    (k:m:bs,n:l:cs) | k == l && bs == cs -> Right (reverse bs ++ [m,n])
    _ -> Left "batchMatmul: expected matching batches and inner dimensions"

batchMatmul :: Tensor -> Tensor -> Graph Tensor
batchMatmul a b = case productShape (shape a) (shape b) of
    Left e -> failGraph e
    Right s -> emitFrom [a,b] s (MatMul (nodeId a) (nodeId b))

-- Keep the kernel operands rank two and one, even for scalar token IDs.
embedding :: Tensor -> Tensor -> Graph Tensor
embedding table ids = case shape table of
    [rows,w] | rows <= 16777216 -> do
        let n = numel (shape ids)
        flat <- reshape [n] ids
        values <- emitFrom [table,flat] [n,w] (GatherRows (nodeId table) (nodeId flat))
        reshape (shape ids ++ [w]) values
    _ -> failGraph "embedding: expected [vocabulary,width] with FP32-addressable rows"

scatterRows :: Int -> Tensor -> Tensor -> Graph Tensor
scatterRows rows values ids = case (shape values,shape ids) of
    ([n,w],[m]) | n == m && rows <= 16777216 ->
        emitFrom [values,ids] [rows,w] (ScatterRows rows (nodeId values) (nodeId ids))
    _ -> failGraph "invalid scatterRows"

-- Llama checkpoint convention: weights [out, in], activations [..., in].
linearProjection :: Tensor -> Tensor -> Graph Tensor
linearProjection weight x = case (shape weight, reverse (shape x)) of
    ([outputDim,inputDim], activationDim:batchDimsReversed) | inputDim == activationDim -> do
        flatInput <- reshape [product batchDimsReversed, inputDim] x
        transposedWeight <- transpose weight
        projected <- matmul flatInput transposedWeight
        reshape (reverse batchDimsReversed ++ [outputDim]) projected
    _ -> failGraph "linear: incompatible shapes"

external :: Shape -> StorageId -> Graph Tensor
external s i = do
    check (i >= 0) "invalid storage id"
    emit s (External i)

slice :: Int -> Int -> Int -> Tensor -> Graph Tensor
slice axis start count x = do
    let s = shape x
    check (axis >= 0 && axis < length s) "invalid slice axis"
    check (start >= 0 && count > 0 && start <= s !! axis && count <= s !! axis - start) "invalid slice range"
    emitFrom [x] (take axis s ++ [count] ++ drop (axis+1) s) (Slice axis start (nodeId x))

-- Capacity-shaped prefix primitives; extent is a scalar FP32 integer slot.
prefixScores :: Tensor -> Tensor -> Tensor -> Graph Tensor
prefixScores q k n = case (shape q,shape k) of
    ([1,h,d],[cap,j,e]) -> do
        check (d==e && h `mod` j==0 && shape n==[] && cap<=16777216) "invalid prefix scores"
        emitFrom [q,k,n] [h,cap] (PrefixScores (nodeId q) (nodeId k) (nodeId n))
    _ -> failGraph "invalid prefix scores rank"
prefixSoftmax :: Tensor -> Tensor -> Graph Tensor
prefixSoftmax x n = case shape x of
    [_,cap] -> do
        check (shape n==[] && cap<=16777216) "invalid prefix softmax"
        emitFrom [x,n] (shape x) (PrefixSoftmax (nodeId x) (nodeId n))
    _ -> failGraph "invalid prefix softmax rank"
prefixValues :: Tensor -> Tensor -> Tensor -> Graph Tensor
prefixValues x v n = case (shape x,shape v) of
    ([h,cap],[c,j,d]) -> do
        check (cap==c && h `mod` j==0 && shape n==[] && cap<=16777216) "invalid prefix values"
        emitFrom [x,v,n] [1,h,d] (PrefixValues (nodeId x) (nodeId v) (nodeId n))
    _ -> failGraph "invalid prefix values rank"

validateGraph :: Tensor -> [Node] -> Either String ()
validateGraph out = validateMany [out]

-- Check topology once even when the caller asks for many gradients.
validateMany :: [Tensor] -> [Node] -> Either String ()
validateMany outs ns = go 0 (Nothing,Nothing) ns
  where
    -- Only earlier nodes are visible, even though the index covers the graph.
    -- Unary and binary chains often use only the last two nodes.
    table = I.index (zip [0..] ns)
    ensure True _ = Right ()
    ensure False e = Left e
    resolve limit (a,b) i
        | i == limit-1 = a
        | i == limit-2 = b
        | otherwise = I.findIndex i table
    get (limit,consumer,previous) i
        | i < 0 || i >= limit = Left "invalid graph reference"
        | otherwise = case resolve limit previous i of
            Nothing -> Left "invalid graph reference"
            Just (Node _ s producer) -> do
                ensure (allowed i producer consumer) "prefix intermediate escaped"
                return s
    -- Undefined prefix tails must never be read or exported.
    allowed i (PrefixScores _ _ n) (Just (PrefixSoftmax a z)) = a == i && z == n
    allowed _ (PrefixScores _ _ _) _ = False
    allowed i (PrefixSoftmax _ n) (Just (PrefixValues a b z)) = a == i && b /= i && z == n
    allowed _ (PrefixSoftmax _ _) _ = False
    allowed _ _ _ = True
    output env out = do
        s <- get env (nodeId out)
        ensure (s == shape out) "invalid output shape"
    go i previous [] = mapM_ (output (i,Nothing,previous)) outs
    go i previous@(lastNode,_) (node@(Node j s op):rest) = do
        let env = (i,Just op,previous)
        ensure (i == j && validShape s) "invalid node id or shape"
        expected <- case op of
            Input xs -> ensure (length xs == numel s) "invalid input" >> return s
            External k -> ensure (k >= 0) "invalid storage id" >> return s
            Fill _ -> return s
            Unary _ a -> get env a
            Binary _ a b -> do x <- get env a; y <- get env b; broadcastShape x y
            Reshape a -> do x <- get env a; ensure (numel x == numel s) "invalid reshape"; return s
            Permute axes a -> do
                x <- get env a
                ensure (length axes == length x && all (`elem` axes) [0..length x-1]) "invalid permutation"
                return (map (x !!) axes)
            Expand a -> do x <- get env a; broadcastShape s x
            Slice axis start a -> do
                x <- get env a
                ensure (axis >= 0 && axis < length x && length s == length x) "invalid slice axis"
                ensure (start >= 0 && start <= x !! axis && s !! axis <= x !! axis - start) "invalid slice range"
                return (take axis x ++ [s !! axis] ++ drop (axis+1) x)
            PrefixScores a b n -> do
                x <- get env a; y <- get env b; z <- get env n
                case (x,y,z) of
                    ([1,h,d],[cap,j,e],[]) | d==e && h `mod` j==0 && cap<=16777216 -> return [h,cap]
                    _ -> Left "invalid prefix scores"
            PrefixSoftmax a n -> do
                x <- get env a; z <- get env n
                case (x,z) of
                    ([_,cap],[]) | cap<=16777216 -> return x
                    _ -> Left "invalid prefix softmax"
            PrefixValues a b n -> do
                x <- get env a; y <- get env b; z <- get env n
                case (x,y,z) of
                    ([h,cap],[c,j,d],[]) | cap==c && h `mod` j==0 && cap<=16777216 -> return [1,h,d]
                    _ -> Left "invalid prefix values"
            Sum axis a -> reduction env axis a
            Maximum axis a -> reduction env axis a
            ShiftMaximum axis a -> reduction env axis a
            MatMul a b -> do
                x <- get env a; y <- get env b
                productShape x y
            GatherRows a b -> do
                x <- get env a; y <- get env b
                case (x,y) of
                    ([rows,w],[n]) | rows <= 16777216 -> return [n,w]
                    _ -> Left "invalid gatherRows"
            ScatterRows rows a b -> do
                x <- get env a; y <- get env b
                case (x,y) of
                    ([n,w],[m]) | n == m && rows <= 16777216 -> return [rows,w]
                    _ -> Left "invalid scatterRows"
        ensure (s == expected) "inconsistent node shape"
        go (i+1) (Just node,lastNode) rest
    reduction env axis a = do
        x <- get env a
        ensure (axis >= 0 && axis < length x) "invalid reduction axis"
        return (take axis x ++ [1] ++ drop (axis+1) x)

opRefs :: Op -> [NodeId]
opRefs op = case op of
    External _ -> []; Slice _ _ a -> [a]; Input _ -> []; Fill _ -> []; Unary _ a -> [a]; Binary _ a b -> [a,b]
    Reshape a -> [a]; Permute _ a -> [a]; Expand a -> [a]
    PrefixScores a b n -> [a,b,n]; PrefixSoftmax a n -> [a,n]; PrefixValues a b n -> [a,b,n]
    GatherRows a b -> [a,b]; ScatterRows _ a b -> [a,b]
    Sum _ a -> [a]; Maximum _ a -> [a]; ShiftMaximum _ a -> [a]; MatMul a b -> [a,b]

-- CSE only for immutable pure operations; Input and Fill retain identity.
-- Canonical references are rewritten before comparing structural keys.
cseGraph :: [Tensor] -> [Node] -> ([Tensor],[Node])
cseGraph os ns = let (out,nodes,_) = cseGraphIds os ns in (out,nodes)

-- Original IDs in emission order map to canonical IDs after CSE.
cseGraphIds :: [Tensor] -> [Node] -> ([Tensor],[Node],[NodeId])
cseGraphIds os ns = (map (\t -> at (nodeId t) mapping) os, reverse nodes,
    [nodeId (at i mapping) | Node i _ _ <- ns]) where
    -- Validated graphs have consecutive IDs. Bucket collisions always
    -- fall back to exact shape and operation equality.
    count = length ns
    slots x = I.index [(i,x) | i <- [0..count-1]]
    at i env = case I.findIndex i env of
        Just x -> x
        Nothing -> error "invalid CSE reference"
    (mapping,_,nodes,_) = foldl' step (slots (error "forward CSE reference"),slots [],[],0) ns
    step (env,buckets,acc,next) (Node i sh op) =
        let r a = nodeId (at a env)
            op' = case op of
                Slice ax st a -> Slice ax st (r a)
                Unary u a -> Unary u (r a)
                Binary b a c -> Binary b (r a) (r c)
                Reshape a -> Reshape (r a)
                Permute ax a -> Permute ax (r a)
                Expand a -> Expand (r a)
                Sum ax a -> Sum ax (r a)
                Maximum ax a -> Maximum ax (r a)
                ShiftMaximum ax a -> ShiftMaximum ax (r a)
                GatherRows a b -> GatherRows (r a) (r b)
                ScatterRows n a b -> ScatterRows n (r a) (r b)
                MatMul a b -> MatMul (r a) (r b)
                PrefixScores a b n -> PrefixScores (r a) (r b) (r n)
                PrefixSoftmax a n -> PrefixSoftmax (r a) (r n)
                PrefixValues a b n -> PrefixValues (r a) (r b) (r n)
                _ -> op
            emitNew bs = (I.replace i (Tensor next sh) env,bs,Node next sh op':acc,next+1)
            intern key =
                let bucket = key `mod` count
                    candidates = at bucket buckets
                in case [j | Node j s o <- candidates, s == sh, o == op'] of
                    j:_ -> (I.replace i (Tensor j sh) env,buckets,acc,next)
                    [] -> emitNew (I.replace bucket (Node next sh op':candidates) buckets)
        in case op' of
            Input _ -> emitNew buckets
            Fill _ -> emitNew buckets
            External k -> intern k
            Slice _ start a -> intern (31*a + start)
            _ -> intern (foldl' (\h a -> h*31 + a) 0 (opRefs op'))

-- Snapshot live operands in reverse emission order. Backward nodes appended
-- by the caller cannot enter this snapshot. Reject frozen runner outputs.
graphTape :: [Tensor] -> Graph [(Tensor, Op)]
graphTape args = Graph $ \i ns -> do
    mapM_ requireLive args
    Right ([(Live j s, op) | Node j s op <- ns], i, ns)
