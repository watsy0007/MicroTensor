-- | Inspect the scheduled native graph. Memory units are FP32 payload
-- bytes, excluding descriptors, interpreter stacks, heap and dataset.
module Compiler.Training (inspect, inspectBound) where

import Tensor
import Runtime.Plan
import Runtime.Memory (LiveRange(..), liveRanges)
import Compiler.Plan (deps)

inspect :: [Shape] -> [Shape] -> [Shape] -> Plan -> [(Int,Int,Int)] -> [(String,Integer)]
inspect = inspectBound []

inspectBound :: [NodeId] -> [Shape] -> [Shape] -> [Shape] -> Plan -> [(Int,Int,Int)] -> [(String,Integer)]
inspectBound bound ps inputs aux (Plan arena tasks env outputs _) phases =
    [("parameters",elements ps),("slots",elements aux),
     ("bank_bytes",bank),("batch_bytes",batch),("arena_bytes",space),
     ("peak_live_bytes",maximum live),("materialized_bytes",sum (map bytes commands)),
     ("output_bytes",4*elements (map shape outputs)),
     ("session_payload_bytes",2*(bank+constants)+max 4 space+batch+4)]
     ++ perPhase ["forward","backward","optimizer"] phases commands (tail live)
  where
    elements = sum . map (toInteger . numel)
    bank = 4*elements (ps ++ aux)
    batch = 4*elements inputs
    space = 4*toInteger arena
    commands = map fst tasks
    constants = 4*elements [s | Plain (Node _ s (Input _)) <- commands]
    view i = case lookup i env of
        Just v -> v
        Nothing -> error "missing training view"
    root i = let View r _ _ _ = view i in r
    binding (Plain (Node _ _ (External _))) = True
    binding (Plain (Node _ _ (Input _))) = True
    binding _ = False
    bytes t | binding t = 0
            | otherwise = 4*toInteger (numel (tshape t))
    -- Alias tasks are absent from the schedule. Every consumer and output
    -- extends the inclusive lifetime of the physical allocation it reads.
    ranges = liveRanges [] (map (root . nodeId) outputs)
        [(tid t,map root (deps t)) | t <- commands]
    allocated = zip ranges [if tid t `elem` bound then 0 else bytes t | t <- commands]
    live = [sum [b | (LiveRange _ lo hi,b) <- allocated, lo <= j, j <= hi]
           | j <- [0..length tasks+1]]
    macs (Plain (Node _ s (MatMul a _))) =
        let View _ _ dims _ = view a in toInteger (numel s)*toInteger (last dims)
    macs _ = 0
    perPhase [] [] [] _ = []
    perPhase (label:ls) ((raw,unique,n):ns) ts peaks =
        let (group,rest) = splitAt n ts
            (during,later) = splitAt n peaks
            kernels = filter (not . binding) group
            count :: [a] -> Integer
            count xs = toInteger (length xs)
            row = [("peak_live_bytes",maximum (0:during)),("nodes",toInteger raw),("unique",toInteger unique),
                   ("commands",toInteger n),("kernels",count kernels),
                   ("matmuls",count [() | Plain (Node _ _ (MatMul _ _)) <- group]),
                   ("macs",sum (map macs group)),
                   ("fills",count [() | Plain (Node _ _ (Fill _)) <- group]),
                   ("fused",count [() | Fused _ _ _ <- group]),
                   ("written_bytes",sum (map bytes group))]
        in [(label ++ "." ++ key,value) | (key,value) <- row] ++ perPhase ls ns rest later
    perPhase _ _ _ _ = error "inconsistent training phases"
