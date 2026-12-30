-- | Pure mathematical expression syntax lowered to Tensor.Graph with structural sharing. No algebraic reassociation is performed.
module Expr where
import Prelude hiding (exp, log, sqrt, sum, maximum)
import Tensor
import qualified Autodiff as AD

data Expr = Ref Tensor | Lit Float | U Unary Expr | B Binary Expr Expr
          | BothE Binary Expr
          | SumE Int Expr | MaxE Int Expr | ShiftMaxE Int Expr | ExactMulE Expr Expr | MeanE Int Expr
          | BatchMatMulE Expr Expr | EmbeddingE Expr Expr
          | MatMulE Expr Expr | LinearE Expr Expr
          | ReshapeE Shape Expr | PermuteE [Int] Expr | ExpandE Shape Expr
          | ArrayE Shape [Float] | InvalidE String | SumAllE Expr | MeanAllE Expr
          | ShareE Expr (Expr -> Expr) | GradE Expr (Expr -> Expr)
          | WithShapeE Expr (Shape -> Expr -> Expr)
          | BoundE Int

-- Same precedence as elementwise multiplication. The right operand is a vector or shared matrix.
infixl 7 |@|
(|@|) :: Expr -> Expr -> Expr
(|@|) = MatMulE

reshapeE, expandE :: Shape -> Expr -> Expr
reshapeE = ReshapeE
expandE = ExpandE

permuteE :: [Int] -> Expr -> Expr
permuteE = PermuteE

transposeE :: Expr -> Expr
transposeE = permuteE [1,0]

-- Remember a repeated operand in the lazy syntax itself. Never inspect
-- binding bodies here: their lexical level is only known during lowering.
pairE :: Binary -> Expr -> Expr -> Expr
pairE op a b
    | sameWith Nothing a b = BothE op a
    | otherwise = B op a b

instance Num Expr where
    (+) = pairE Add
    (-) = pairE Sub
    (*) = pairE Mul
    negate = U Neg
    fromInteger = Lit . fromInteger
    abs _ = InvalidE "Expr.abs unsupported"
    signum _ = InvalidE "Expr.signum unsupported"

instance Fractional Expr where
    (/) = pairE Div
    fromRational = Lit . fromRational

exp, log, sqrt :: Expr -> Expr
exp = U Exp
log = U Log
sqrt = U Sqrt

sum, maximum, mean :: Int -> Expr -> Expr
sum = SumE
maximum = MaxE
mean = MeanE

-- Compatibility with the original expression API.
expE, sqrtE, logE :: Expr -> Expr
expE = exp
sqrtE = sqrt
logE = log

-- Structural sharing within one pure expression. Do not equate signed zeros.
sameFloat :: Float -> Float -> Bool
sameFloat a b = a == b && (a /= 0 || 1/a == 1/b)

-- Compare lengths and elements in a single pass, stopping at the first mismatch.
sameArray :: [Float] -> [Float] -> Bool
sameArray [] [] = True
sameArray (x:xs) (y:ys) = sameFloat x y && sameArray xs ys
sameArray _ _ = False

-- Compare bodies under the same fresh lexical level. Nested binders
-- increment the level so a capture cannot alias the inner argument.
sameAt :: Int -> Expr -> Expr -> Bool
sameAt depth = sameWith (Just depth)

sameWith :: Maybe Int -> Expr -> Expr -> Bool
sameWith level = same
  where
    binding a f b g = case level of
        Nothing -> False
        Just depth -> let v = BoundE depth in same a b && sameAt (depth+1) (f v) (g v)
    same (BoundE i) (BoundE j) = i == j
    same (ShareE a f) (ShareE b g) = binding a f b g
    same (GradE a f) (GradE b g) = binding a f b g
    same (Ref a) (Ref b) = a == b
    same (Lit a) (Lit b) = sameFloat a b
    same (ArrayE s xs) (ArrayE t ys) =
        s == t && sameArray xs ys
    same (MeanAllE x) (MeanAllE y) = same x y
    same (SumAllE x) (SumAllE y) = same x y
    same (U u a) (U v b) = u == v && same a b
    same (BothE u a) (BothE v b) = u == v && same a b
    same (BothE u a) (B v b c) = u == v && same a b && same a c
    same (B u a b) (BothE v c) = u == v && same a c && same b c
    same (B u a b) (B v c d) = u == v && same a c && same b d
    same (SumE i a) (SumE j b) = i == j && same a b
    same (MaxE i a) (MaxE j b) = i == j && same a b
    same (ShiftMaxE i a) (ShiftMaxE j b) = i == j && same a b
    same (ExactMulE a b) (ExactMulE c d) = same a c && same b d
    same (MeanE i a) (MeanE j b) = i == j && same a b
    same (BatchMatMulE a b) (BatchMatMulE c d) = same a c && same b d
    same (EmbeddingE a b) (EmbeddingE c d) = same a c && same b d
    same (MatMulE a b) (MatMulE c d) = same a c && same b d
    same (LinearE a b) (LinearE c d) = same a c && same b d
    same (ReshapeE s x) (ReshapeE t y) = s == t && same x y
    same (PermuteE s x) (PermuteE t y) = s == t && same x y
    same (ExpandE s x) (ExpandE t y) = s == t && same x y
    same _ _ = False

-- Collapse leading axes into rows. Only axes introduced for vectors
-- disappear, so original singleton batch and matrix axes survive.
matmulShared :: Tensor -> Tensor -> Graph Tensor
matmulShared a b = case (reverse (shape a), shape b) of
    ([], _) -> failGraph "matmul: scalar left operand"
    (_, []) -> failGraph "matmul: scalar right operand"
    (k:rows, l:cols) -> do
        check (length cols <= 1) "matmul: batched right operand unsupported"
        check (k == l) "matmul: inner dimensions differ"
        left <- view [product rows,k] a
        right <- view [k,product cols] b
        result <- matmul left right
        view (reverse rows ++ cols) result
  where
    view dims t = if dims == shape t then return t else reshape dims t

-- The environment caches structurally equal subexpressions within this call.
-- Traverse left before right to preserve graph construction order.
lower :: Expr -> Graph Tensor
lower = lowerIn 0 []

-- Bind an existing graph input without creating an expression literal.
lowerUnary :: (Expr -> Expr) -> Tensor -> Graph Tensor
lowerUnary f = lower . f . Ref

-- Each binding has a private cache. Only lexical arguments cross scopes.
lowerIn :: Int -> [(Int,Tensor)] -> Expr -> Graph Tensor
lowerIn depth scope e = fmap fst (go [] e)
  where
    go env x = case [t | (k,t) <- env, sameAt depth k x] of
        t:_ -> return (t,env)
        [] -> do
            (t,env') <- build env x
            return (t,(x,t):env')
    body = lowerBody depth scope
    build env (BoundE i) = case lookup i scope of
        Just t -> return (t,env)
        Nothing -> failGraph "unbound expression variable"
    -- Shape-dependent bodies are opaque to sameWith until lowering.
    -- Bind the operand once, retaining the surrounding lexical scope.
    build env (WithShapeE x f) = do
        (arg,env') <- go env x
        t <- body (f (shape arg)) arg
        return (t,env')
    build env (ShareE x f) = do
        t <- lowerIn depth scope x >>= body f
        return (t,env)
    build env (GradE x f) = do
        source <- lowerIn depth scope x
        (_,dx) <- differentiate source (body f)
        return (dx,env)
    build env (Ref t) = return (t,env)
    build env (Lit x) = do t <- scalar x; return (t,env)
    build env (InvalidE msg) = failGraph msg
    build env (ArrayE s xs) = do t <- input s xs; return (t,env)
    build env (SumAllE x) = one env x (total sumAlong)
    build env (MeanAllE x) = one env x (total meanAlong)
    build env (U op x) = one env x (unary op)
    -- Keep both graph edges, including both contributions to the VJP.
    build env (BothE op x) = one env x (\a -> binary op a a)
    build env (B op x y) = two env x y (binary op)
    build env (BatchMatMulE x y) = two env x y batchMatmul
    build env (EmbeddingE x y) = two env x y embedding
    build env (MatMulE x y) = two env x y matmulShared
    build env (LinearE w x) = two env w x linearProjection
    build env (ReshapeE s x) = one env x (reshape s)
    build env (PermuteE axes x) = one env x (permute axes)
    build env (ExpandE s x) = one env x (expand s)
    build env (SumE axis x) = one env x (sumAlong axis)
    build env (MaxE axis x) = one env x (maxAlong axis)
    build env (ShiftMaxE axis x) = one env x (shiftMaximum axis)
    build env (ExactMulE x y) = two env x y $ \a b -> do
        check (shape a == shape b) "expected equal shapes without broadcasting"
        mul a b
    build env (MeanE axis x) = one env x (meanAlong axis)
    -- Flatten in logical row-major order, including non-contiguous views.
    total reduceAll t = case shape t of
        [] -> return t
        [_] -> reduceAll 0 t >>= reshape []
        s -> reshape [numel s] t >>= reduceAll 0 >>= reshape []
    one env x f = do
        (a,e1) <- go env x
        t <- f a
        return (t,e1)
    two env x y f = do
        (a,e1) <- go env x
        (b,e2) <- go e1 y
        t <- f a b
        return (t,e2)

lowerBody :: Int -> [(Int,Tensor)] -> (Expr -> Expr) -> Tensor -> Graph Tensor
lowerBody depth scope f arg = lowerIn (depth+1) ((depth,arg):scope) (f (BoundE depth))

-- Even a captured argument with the same value needs its own AD target.
differentiate :: Tensor -> (Tensor -> Graph Tensor) -> Graph (Tensor,Tensor)
differentiate source body = do
    arg <- reshape (shape source) source
    loss <- body arg
    dx <- AD.grad loss arg
    return (loss,dx)
