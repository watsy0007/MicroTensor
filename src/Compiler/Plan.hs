-- | Pure tensor planning. Single-output compilation preserves mutable input
-- IDs. Multi-output compilation performs CSE before scheduling.
module Compiler.Plan (compile, compileWith, compileMany, compileMarked, compileUpdates, deps, compileGenerated) where

import Tensor
import NodeIndex (index, findIndex)
import Runtime.Plan
import Runtime.Dependency (useCounts, reachable)
import Runtime.Memory (allocateSlot)
import Data.List (foldl', group, groupBy, insertBy, sort)

-- Only generated kernels can consume Reduced and RowFused tasks.
data CompileMode = Native | Generated | Updates [NodeId]

leaves (Load a) = [a]
leaves (U _ a) = leaves a
leaves (B _ a b) = leaves a ++ leaves b
deps (Plain (Node _ _ op)) = opRefs op
deps (Fused _ _ e) = leaves e
deps (Reduced _ _ _ _ e) = leaves e
deps (RowFused _ _ _ _ e r ep) = leaves e ++ filter (/= r) (leaves ep)
groupByKey = groupBy (\a b -> fst a == fst b)
at i xs = case findIndex i xs of Just x -> x; Nothing -> error "invalid indexed plan reference"
get i xs = case lookup i xs of Just x -> x; Nothing -> error "invalid plan reference"
-- Fuse only single-consumer elementwise nodes; cap expression size to bound interpreter overhead.
compile :: Graph Tensor -> Either String Plan
compile = compileWith []
-- Only explicitly designated input nodes may be updated.
compileWith :: [NodeId] -> Graph Tensor -> Either String Plan
compileWith mutable g = do
    (out,ns) <- runStorageGraphMany (fmap (:[]) g)
    compileNodes Native mutable out ns

compileMany :: Graph [Tensor] -> Either String Plan
compileMany g = do
    (out,ns) <- runStorageGraphMany g
    let (os,nodes) = cseGraph out ns
    compileNodes Native [] os nodes

-- Each triple counts raw nodes, unique nodes and scheduled tasks for a
-- phase. CSE emits in first-occurrence order. Fusion belongs to its result node.
compileMarked :: Graph ([Tensor],[Int]) -> Either String (Plan,[(Int,Int,Int)])
compileMarked = compileUpdates 0

-- Allow one more level only at the requested parameter outputs after
-- the loss. This keeps sqrt(v / correction) in the update expression.
compileUpdates :: Int -> Graph ([Tensor],[Int]) -> Either String (Plan,[(Int,Int,Int)])
compileUpdates n g = do
    (out,ns,marks) <- runMarkedGraph g
    let (os,nodes,ids) = cseGraphIds out ns
        ends = marks ++ [length ns]
    if any (<0) marks || ends /= sort ends then Left "invalid phase boundaries" else do
        let mode = if n == 0 then Native else Updates (map nodeId (take n (drop 1 os)))
        plan@(Plan _ tasks _ _ _) <- compileNodes mode [] os nodes
        let cut i = let unique = 1 + maximum ((-1):take i ids)
                    in (i,unique,length (takeWhile ((<unique) . tid . fst) tasks))
            diff (a,b,c) (d,e,f) = (a-d,b-e,c-f)
            cuts = map cut ends
        return (plan,zipWith diff cuts ((0,0,0):cuts))

compileGenerated :: Graph [Tensor] -> Either String Plan
compileGenerated g = do
    (out,ns) <- runStorageGraphMany g
    let (os,nodes) = cseGraph out ns
    compileNodes Generated [] os nodes

-- Compile in dependency order: fuse, prune, resolve views, compute last uses,
-- then allocate arena slots. External and input roots own no arena space.
compileNodes :: CompileMode -> [NodeId] -> [Tensor] -> [Node] -> Either String Plan
compileNodes mode mutable out ns = do
    let table = index [(i,(s,op)) | Node i s op <- ns]
        counts = index (useCounts (map nodeId out) [(i,opRefs op) | Node i _ op <- ns])
        uses a = case findIndex a counts of Just n -> n; Nothing -> 0
        expr depth a = case findIndex a table of
            Just (_,Unary u b) | depth > 0 && uses a == 1 -> U u (expr (depth-1) b)
            Just (_,Binary b x y) | depth > 0 && uses a == 1 -> B b (expr (depth-1) x) (expr (depth-1) y)
            _ -> Load a
        reduction a = case findIndex a table of
            Just ([rows,1],Sum 1 b) -> source rows SumRows b
            Just ([rows,1],Maximum 1 b) -> source rows MaxRows b
            _ -> Nothing
        source rows op b = case findIndex b table of
            Just ([r,d],_) | r == rows -> Just (rows,d,op,expr 4 b)
            _ -> Nothing
        -- Only a single row-local reduction, with matching rank-2 output.
        -- Other consumers remain reachable through their original dependencies.
        fuse i s e = case (mode,s,group (sort (leaves e))) of
            (Generated,[rows,cols],ls) -> case [(a,d,op,p) | a:_ <- ls, uses a == 1,
                Just (r,d,op,p) <- [reduction a], r == rows, d == cols] of
                [(a,d,op,p)] -> RowFused i s op d p a e
                _ -> Fused i s e
            _ -> Fused i s e
        task n@(Node i s op) = case op of
            Unary u a -> fuse i s (U u (expr 4 a))
            Binary b a c ->
                let depth = case mode of
                        Updates ids | i `elem` ids -> 5
                        _ -> 4
                in fuse i s (B b (expr depth a) (expr depth c))
            _ | Generated <- mode, Just (_,d,r,p) <- reduction i -> Reduced i s r d p
            _ -> Plain n
        -- Reverse reachability removes inlined and dead nodes.
        tasks = reachable tid deps (map nodeId out) (map task ns)
        -- Resolve aliases before liveness: every reader extends the root lifetime.
        layout t = case t of
            Plain (Node _ s (Permute axes a)) -> let View r o _ st = at a logical in Just (View r o s (map (st !!) axes))
            Plain (Node _ s (Expand a)) -> let View r o old st = at a logical in Just (View r o s (broadcastSteps s old st))
            Plain (Node _ s (Reshape a)) -> let View r o old st = at a logical in if st == strides old then Just (View r o s (strides s)) else Nothing
            Plain (Node _ s (Slice axis start a)) -> let View r o _ st = at a logical in Just (View r (o + start * (st !! axis)) s st)
            _ -> Nothing
        -- Tasks retain increasing IDs after pruning. Aliases refer only to earlier tasks.
        logical = index [(tid t,maybe (View (tid t) 0 (tshape t) (strides (tshape t))) id (layout t))
                        | t <- tasks]
        root a = let View r _ _ _ = at a logical in r
        lasts = index [(fst (head xs),maximum (map snd xs)) | xs <- groupByKey (sort ([(root (nodeId o),length tasks+1) | o <- out] ++ [(root a,j) | (j,t) <- zip [1..] tasks,a <- deps t]))]
        lastUse a = case findIndex a lasts of Just j -> j; Nothing -> 0
        -- In batched attention, a tiny reduction can occupy a large score
        -- slot. Prefer the smallest fit. Rank-2 Metal training schedules
        -- rely on the original first-fit reuse pattern.
        bestFit = case mode of
            Updates _ -> any batched tasks
            _ -> False
        batched (Plain (Node _ s (MatMul _ _))) = length s > 2
        batched _ = False
        -- allocateSlot promotes the chosen slot, leaving the tail sorted.
        reorder (x:xs) | bestFit = insertBy (\(_,a,_) (_,b,_) -> compare a b) x xs
        reorder xs = xs
        alloc (total,slots,placed,env) (j,t) =
            let View r delta s st = at (tid t) logical in
            if r /= tid t then let View _ o _ _ = get r env in (total,slots,placed,(tid t,View r (o+delta) s st):env)
            else case t of
              Plain (Node _ _ (External _)) -> (total,slots,(t,0):placed,(r,View r 0 s st):env)
              Plain (Node _ _ (Input _)) -> (total,slots,(t,0):placed,(r,View r 0 s st):env)
              _ -> let (o,newTotal,slots') = allocateSlot total slots j (lastUse r) (numel s)
                   in (newTotal,reorder slots',(t,o):placed,(r,View r o s st):env)
        bound=sum [toInteger (numel (tshape t)) | t <- tasks]
    if bound > toInteger (maxBound :: Int) `div` 4 then Left "arena overflow" else
        let (n,_,ts,env)=foldl' alloc (0,[],[],[]) (zip [1..] tasks)
        in if all (`elem` [i | (Plain (Node i _ (Input _)),_) <- ts]) mutable
           then Right (Plan n (reverse ts) env out mutable) else Left "invalid mutable slot"
