module Tensor where

import Data.List (foldl')

type Shape = [Int]
type NodeId = Int

data Unary = Neg | Exp | Log | Sqrt deriving (Eq, Show)
data Binary = Add | Sub | Mul | Div deriving (Eq, Show)
data Op = Input [Float] | Fill Float | Unary Unary NodeId
        | Binary Binary NodeId NodeId | Reshape NodeId
        | Permute [Int] NodeId | Expand NodeId
        | Sum Int NodeId | Maximum Int NodeId | MatMul NodeId NodeId
        deriving (Show)

data Node = Node NodeId Shape Op deriving (Show)
data Tensor = Tensor NodeId Shape deriving (Eq, Show)

shape :: Tensor -> Shape
shape (Tensor _ s) = s
nodeId :: Tensor -> NodeId
nodeId (Tensor i _) = i

-- Explicit graph builder: sharing is explicit through Tensor handles.
newtype Graph a = Graph (Int -> [Node] -> Either String (a, Int, [Node]))
instance Functor Graph where
    fmap f m = m >>= return . f
instance Applicative Graph where
    pure x = Graph $ \i ns -> Right (x, i, ns)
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

runGraph :: Graph Tensor -> Either String (Tensor, [Node])
runGraph (Graph f) = case f 0 [] of
    Left e -> Left e
    Right (t,_,ns) -> Right (t, reverse ns)

-- Bound FP32 byte size before conversion to machine Int.
numel :: Shape -> Int
numel = product
validShape :: Shape -> Bool
validShape s = all (> 0) s && product (map toInteger s) <= toInteger (maxBound :: Int) `div` 4
emit :: Shape -> Op -> Graph Tensor
emit s op = do
    check (validShape s) "invalid or overflowing shape (zero dimensions unsupported)"
    Graph $ \i ns -> Right (Tensor i s, i + 1, Node i s op:ns)

input :: Shape -> [Float] -> Graph Tensor
input s xs = do
    check (validShape s && length xs == numel s) "input size mismatch"
    emit s (Input xs)
fill :: Shape -> Float -> Graph Tensor
fill s x = emit s (Fill x)

scalar :: Float -> Graph Tensor
scalar = fill []

broadcastShape :: Shape -> Shape -> Either String Shape
broadcastShape a b = fmap reverse (go (reverse a) (reverse b)) where
    go [] ys = Right ys
    go xs [] = Right xs
    go (x:xs) (y:ys)
        | x == y || x == 1 || y == 1    = fmap (max x y :) (go xs ys)
        | otherwise                     = Left "incompatible broadcast shapes"

unary :: Unary -> Tensor -> Graph Tensor
unary op x = emit (shape x) (Unary op (nodeId x))
binary :: Binary -> Tensor -> Tensor -> Graph Tensor
binary op a b = case broadcastShape (shape a) (shape b) of
    Left e -> failGraph e
    Right s -> emit s (Binary op (nodeId a) (nodeId b))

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
    emit s (Reshape (nodeId x))

permute :: [Int] -> Tensor -> Graph Tensor
permute axes x = do
    let s = shape x; r = length s
    check (length axes == r && all (`elem` axes) [0..r-1]) "invalid permutation"
    emit (map (s !!) axes) (Permute axes (nodeId x))

transpose :: Tensor -> Graph Tensor
transpose x = do
    check (length (shape x) == 2) "transpose requires rank 2"
    permute [1, 0] x

expand :: Shape -> Tensor -> Graph Tensor
expand s x = case broadcastShape s (shape x) of
    Right t | t == s -> emit s (Expand (nodeId x))
    _ -> failGraph "invalid expand"

reduce :: (Int -> NodeId -> Op) -> Int -> Tensor -> Graph Tensor
reduce op axis x = do
    let s = shape x; r = length s; a = if axis < 0 then r + axis else axis
    check (a >= 0 && a < r) "invalid reduction axis"
    emit ( take a s ++ [1] ++ drop (a + 1) s) (op a (nodeId x))

sumAlong, maxAlong :: Int -> Tensor -> Graph Tensor
sumAlong = reduce Sum
maxAlong = reduce Maximum

meanAlong :: Int -> Tensor -> Graph Tensor
meanAlong axis x = do
    y <- sumAlong axis x
    let s = shape x; a = if axis < 0 then length s + axis else axis
    n <- scalar (fromIntegral (s !! a))
    divide y n

matmul :: Tensor -> Tensor -> Graph Tensor
matmul a b = case (shape a, shape b) of
    ([m, k], [l, n]) | k == l -> emit [m, n] (MatMul (nodeId a) (nodeId b))
    _ -> failGraph "matmul requires compatible rank-2 tensors"
