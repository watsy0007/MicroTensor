-- | Compile a fixed-capacity Model.FFN once, independently of layer weights.
module Compiler.FFN (Template, Step(..), Projection(..), compile, steps, slots, capacity) where

import Compiler.Plan (compileGenerated)
import Model.FFN (ffn)
import Runtime.Plan
import Runtime.Memory
import Tensor
import Control.Monad (unless)
import Data.List (nub)

data Projection = Gate | Up | Down deriving (Eq,Show)
-- Slots are workspace offsets in elements. Hidden input/output is external.
data Step = Normalize Int | Project Projection Int Int | Activate Int Int | Residual Int
    deriving (Eq,Show)
data Template = Template Integer [(Int,Integer)] [Step]
capacity :: Template -> Integer
capacity (Template m _ _) = m
slots :: Template -> [(Int,Integer)]
slots (Template _ sizes _) = sizes
steps :: Template -> [Step]
steps (Template _ _ ops) = ops

compile :: Integer -> Integer -> Integer -> Double -> Either String Template
compile rows width hidden eps = do
    let limit = toInteger (maxBound :: Int) `div` 4
    unless (all (>0) [rows,width,hidden] && all (<=limit) [rows*width,rows*hidden,width*hidden])
        (Left "FFN: invalid dimensions")
    unless (eps > 0 && not (isInfinite eps)) (Left "FFN: invalid epsilon")
    let m = fromInteger rows
        d = fromInteger width
        f = fromInteger hidden
        input = [m,d]
        inner = [m,f]
        e = realToFrac eps
    plan <- compileGenerated $ do
        x <- external input 0
        w <- external [d] 1
        g <- external [f,d] 2
        u <- external [f,d] 3
        o <- external [d,f] 4
        fmap (:[]) (ffn e w g u o x)
    -- Match logical views, never numerical node IDs. Backend kernels retain
    -- their existing RMS, SiLU and add policies, including reduction order.
    let Plan _ ts env outputs _ = plan
        matches i r sh st = case (lookup i env, lookup r env) of
            (Just (View a off s strides'),Just (View b base _ _)) ->
                a == r && b == r && off == base && s == sh && strides' == st
            _ -> False
        dense i r sh = matches i r sh (strides sh)
        trans i r k n = matches i r [k,n] [1,k]
        invalid = "FFN: unsupported fused graph or view"
    case (map fst ts,outputs) of
        ([Plain (Node x _ (External 0)),Plain (Node norm _ (External 1)),
          Plain (Node wg _ (External 2)),Plain (Node wu _ (External 3)),Plain (Node wo _ (External 4)),
          Plain (Node divisor [] (Fill dv)),Plain (Node epsilon [] (Fill ev)),
          RowFused z zs SumRows cols (B Mul (Load x1) (Load x2)) reduction
              (B Mul (Load w) (B Div (Load x3) (U Sqrt (B Add (B Div (Load acc) (Load divId)) (Load ep))))),
          Plain (Node g gs (MatMul gz gw)),Plain (Node u us (MatMul uz uw)),
          Plain (Node one [] (Fill unit)),
          Fused a as (B Mul (B Div (Load g1) (B Add (Load c) (U Exp (U Neg (Load g2))))) (Load u1)),
          Plain (Node o os (MatMul oa ow)),Fused y ys (B Add (Load x4) (Load o1))],[out]) -> do
            unless (all (==input) [zs,os,ys] && all (==inner) [gs,us,as]
                && cols == d && dv == fromIntegral d && ev == e && unit == 1
                && all (==x) [x1,x2,x3,x4] && w == norm && acc == reduction
                && divId == divisor && ep == epsilon && c == one && nodeId out == y
                && dense gz z input && dense uz z input && trans gw wg d f && trans uw wu d f
                && dense g1 g inner && dense g2 g inner && dense u1 u inner
                && dense oa a inner && trans ow wo f d && dense o1 o input) (Left invalid)
            -- Activate updates g in place. Down retains g until it finishes.
            let deps = [(z,[x]),(g,[z]),(u,[z]),(a,[g,u]),(o,[g]),(y,[x,o])]
                sizes = [(z,m*d),(g,m*f),(u,m*f),(o,m*d)]
                lives = [(r,n) | r@(LiveRange i _ _) <- liveRanges [x] [y] deps, Just n <- [lookup i sizes]]
            (_,placed) <- planWorkspace lives
            let blocks = [(off,toInteger (maximum [n | (i,n) <- sizes, lookup i placed == Just off]))
                         | off <- nub (map snd placed)]
            case map (flip lookup placed) [z,g,u,o] of
                [Just nz,Just ng,Just nu,Just no] -> Right (Template rows blocks
                    [Normalize nz,Project Gate nz ng,Project Up nz nu,Activate ng nu,Project Down ng no,Residual no])
                _ -> Left "FFN: missing workspace slot"
        _ -> Left invalid
