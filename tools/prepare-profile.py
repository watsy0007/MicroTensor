from pathlib import Path
out=Path('build/profile-src');out.mkdir(parents=True,exist_ok=True)
for p in Path("src").glob("*.hs"): (out/p.name).write_text(p.read_text())
def patch(name, changes):
    s=Path('src',name+'.hs').read_text()
    for a,b in changes:
        if s.count(a)!=1: raise SystemExit(f'{name}: expected exactly one match: {a[:100]}')
        s=s.replace(a,b)
    (out/(name+'.hs')).write_text(s)
patch('StorageCPU',[
('import Tensor','import Tensor\nimport qualified DetailProfile as P'),
('bracket (mallocArray n >>= \\p -> cFill p (i64 n) 0 >> newMVar (Just p)) close (action . Buffer n)\n  where close v = modifyMVar_ v $ \\p -> case p of Nothing -> return Nothing; Just q -> free q >> return Nothing','P.trackedArray n $ \\p -> do\n        P.timed 9 (cFill p (i64 n) 0)\n        bracket (newMVar (Just p)) (\\v -> modifyMVar_ v (\\_ -> return Nothing)) (action . Buffer n)'),
('bracket (mallocArray (max 1 n)) free','P.trackedArray (max 1 n)'),
('bracket (mallocArray (numel (shape out))) free','P.trackedArray (numel (shape out))'),
('bracket (mallocArray (numel s)) free $ \\p -> do\n        pokeArray','P.trackedArray (numel s) $ \\p -> do\n        pokeArray'),
('Just b -> bracket (mallocArray (numel s)) free','Just b -> P.trackedArray (numel s)'),
('bracket (mallocArray len) free','P.trackedArray len'),
('let copy dst = cCopy dst (ptr (nodeId out)) (i64 (numel os)) (i64 (length os)) ds ss','let copy dst = P.timed 8 (cCopy dst (ptr (nodeId out)) (i64 (numel os)) (i64 (length os)) ds ss)'),
('next (cCopy p (ptr a) count (i64 (length (sh a))) ds ss)','next (P.timed 8 (cCopy p (ptr a) count (i64 (length (sh a))) ds ss))'),
('next (cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx)','next (P.timed 6 (cReduce p (ptr a) count rank ds ss (i64 axis) (i64 (sh a !! axis)) mx))'),
('next (cFuse p table count rank ds cs (i64 len) stack)','next (P.timed 7 (cFuse p table count rank ds cs (i64 len) stack))'),
('next (cFill p count x)','next (P.timed 9 (cFill p count x))'),
('next (cMatmul p (ptr a) count','next (cMatmul p (ptr a) count') if False else ('next (cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1)) (i64 ar) (i64 ac) (i64 br) (i64 bc))','next (P.timed 5 (cMatmul p (ptr a) (ptr b) (i64 (head s)) (i64 (sh a !! 1)) (i64 (s !! 1)) (i64 ar) (i64 ac) (i64 br) (i64 bc)))'),
('sequence_ commands >> copy dst','P.timed 4 (sequence_ commands) >> copy dst'),
('    sequence_ commands\n    copy result\n    peekArray (numel (shape out)) result','    P.timed 4 (sequence_ commands)\n    copy result\n    P.timed 10 $ do\n        xs <- peekArray (numel (shape out)) result\n        foldl\' (\\z x -> x `seq` z) () xs `seq` return xs'),
('sequence_ [copyArray (advancePtr q (j*cols)) (advancePtr p (i*cols)) cols | (j,i) <- zip [0..] ids]', 'P.timed 12 (sequence_ [copyArray (advancePtr q (j*cols)) (advancePtr p (i*cols)) cols | (j,i) <- zip [0..] ids])'),
('module StorageCPU (Plan,','module StorageCPU (forcePlan, Plan,'),
('data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr','data Expr = Load NodeId | U Unary Expr | B Binary Expr Expr deriving (Show)'),
('data Task = Plain Node | Fused NodeId Shape Expr','data Task = Plain Node | Fused NodeId Shape Expr deriving (Show)'),
('data Plan = Plan Int [(Task,Int)] [(NodeId,View)] Tensor [NodeId]','data Plan = Plan Int [(Task,Int)] [(NodeId,View)] Tensor [NodeId]\n-- Force plan structure without serializing it or forcing input float payloads.\nforcePlan (Plan n ts env out mutable) = n `seq` foldl\' (\\z (t,o) -> forceTask t `seq` o `seq` z) () ts `seq` foldl\' (\\z (i,View r o s st) -> i `seq` r `seq` o `seq` ints s `seq` ints st `seq` z) () env `seq` nodeId out `seq` ints (shape out) `seq` ints mutable\n  where\n    ints = foldl\' (\\z x -> x `seq` z) ()\n    forceTask (Plain (Node i s op)) = i `seq` ints s `seq` op `seq` ints (refs op)\n    forceTask (Fused i s e) = i `seq` ints s `seq` expr e\n    expr (Load i) = i `seq` ()\n    expr (U u a) = u `seq` expr a\n    expr (B b a c) = b `seq` expr a `seq` expr c'),
])
patch('KVCache',[
('import Tensor','import Tensor\nimport qualified DetailProfile as P'),
('token = modifyMVar state','token = P.timed 0 $ modifyMVar state'),
('run g bindings action = case S.compile g of\n        Left e -> error e\n        Right plan -> S.withBorrowedBindings plan bindings action','run g bindings action = do\n        plan <- P.timed 1 $ case S.compile g of\n            Left e -> error e\n            Right p -> S.forcePlan p `seq` return p\n        P.record 11 0 (fromIntegral (S.arenaElements plan) * 4)\n        P.timed 2 $ S.withBorrowedBindings plan bindings (\\s -> P.timed 3 (action s))'),
('append pos dst src = S.withPtr','append pos dst src = P.timed 13 $ S.withPtr'),
])
