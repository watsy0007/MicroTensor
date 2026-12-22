{-# LANGUAGE ForeignFunctionInterface #-}
module TestCompilerContracts where
import GraphBoundary (testGraphBoundary)
import CompilerCases
import CasesFFN (ffnCases,invalidFFN)
import TestProjection (testProjection)
import TestFFNPlan (testFFNPlan)
import TestAttentionPlan (testAttentionPlan)
import TestDependency (testDependency)
import TestEffects (testEffects)
import TestCost (testCost)
import TestPrefillContract (testPrefillContract)
import qualified Tensor as T
import Data.List (isPrefixOf)
import Compiler.Kernel
import Compiler.C
import Runtime.Plan
import qualified StorageCPU as S
import Tensor (numel)
import Foreign.C.String (CString,withCString)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peekElemOff)
import Foreign.Marshal.Array (withArray)
import Data.Int (Int64)
import Control.Monad (when, unless,replicateM_)
import System.Environment (getArgs)
import System.CPUTime (getCPUTime)
import System.IO (hPutStrLn, stderr, hFlush)

traceStage :: Bool -> String -> IO ()
traceStage verbose msg = do
    when verbose $ do
        hPutStrLn stderr msg
        hFlush stderr
foreign import ccall "mt_m61_find" findKernel :: CString -> IO Int64
foreign import ccall "mt_m61_run" runKernel :: Int64 -> Ptr Float -> Ptr (Ptr Float) -> Int64 -> IO ()
foreign import ccall "mt_m64_compare"
    compareNative :: Ptr Float -> Ptr Float -> Int64 -> IO Int64

prepare :: S.Generated
prepare env task out table = do
    k@(Launch n slots _) <- either error return (lowerTask env task)
    i <- withCString (kernelKey k) findKernel
    unless (i >= 0) (error "missing AOT kernel")
    ps <- mapM (peekElemOff table) slots
    return (Just (withArray ps (\t -> runKernel i out t (fromIntegral n))))
withBuffers [] f = f []
withBuffers (n:ns) f = S.withBuffer n $ \b -> withBuffers ns (\bs -> f (b:bs))
main = do
    testGraphBoundary
    testCost
    testPrefillContract
    testDependency
    testEffects
    testProjection
    testFFNPlan
    testAttentionPlan
    args <- getArgs
    let selected = filter
            (\(name,_,_,_) -> null names || name `elem` names)
            plans
        verbose = "--verbose" `elem` args
        bench   = "--bench" `elem` args
        names   = filter
            (`notElem` ["--verbose", "--bench"])
            args
    unless (not (null selected)) (error "unknown test case")
    mapM_ reject invalidFFN
    mapM_ (check verbose ("--bench" `elem` args)) selected
    putStrLn ("M6.4 GRAPH: " ++ show (length selected) ++ " PASS")
  where
    reject g = case T.runGraph g of
        Left _ -> return ()
        Right _ -> error "invalid FFN accepted"
    check verbose bench (name,ref,p@(Plan _ ts _ _ _),row) = do
        let rows = length [() | (RowFused _ _ _ _ _ _ _,_) <- ts]
            reductions = length [() | (Reduced _ _ _ _ _,_) <- ts]
            sizes = map numel (S.outputShapes p)
        traceStage verbose ("BEGIN " ++ name)
        traceStage verbose "PLAN CHECK"
        let isFFN = "ffn-" `isPrefixOf` name
            projections = length [() | (Plain (T.Node _ _ (T.MatMul _ _)),_) <- ts]
            fused = length [() | (Fused _ _ _,_) <- ts]
        unless (not isFFN || (projections == 3 && rows + reductions == 1 && fused >= 2)) (error (name ++ ": wrong FFN plan"))
        unless (isFFN || if row then rows == 1 && reductions == 0 else rows == 0 && reductions == 1) (error (name ++ ": wrong fusion"))
        traceStage verbose "PLAN OK"
        traceStage verbose "NATIVE SESSION BEGIN"
        S.withSession ref $ \a -> do
          traceStage verbose "NATIVE SESSION OK"
          traceStage verbose "GENERATED SESSION BEGIN"
          S.withGeneratedSession prepare p $ \b -> do
            traceStage verbose "GENERATED SESSION OK"
            withBuffers sizes $ \xs -> withBuffers sizes $ \ys -> do
              traceStage verbose "BUFFERS OK"
              traceStage verbose "NATIVE RUN BEGIN"
              S.runManyInto a xs
              traceStage verbose "NATIVE RUN OK"
              traceStage verbose "GENERATED RUN BEGIN"
              S.runManyInto b ys
              traceStage verbose "GENERATED RUN OK"
              traceStage verbose "COMPARE BEGIN"
              mapM_ compareOutput (zip3 xs ys sizes)
              case [expected | (key,_,expected) <- ffnCases, key == name] of
                [] -> return ()
                [expected] -> do
                    let verify session = do
                            actual <- S.runSession session
                            unless (length actual == length expected) (error "FFN output size")
                            withArray expected $ \pe -> withArray actual $ \pa -> do
                                ok <- compareNative pe pa (fromIntegral (length expected))
                                unless (ok == 1) (error (name ++ ": independent FFN reference mismatch"))
                    replicateM_ 3 (verify a >> verify b)
                    putStrLn ("FFN REFERENCE + REUSE PASS " ++ name ++ " matmul=" ++ show projections ++ " row=" ++ show rows ++ " reduction=" ++ show reductions ++ " fused=" ++ show fused)
                _ -> error "duplicate FFN case"
              traceStage verbose "COMPARE OK" 
              putStrLn ("OK " ++ name ++ " arena=" ++ show (S.arenaElements ref,S.arenaElements p))
              if bench then do
                  t <- timed (S.runManyInto a xs)
                  u <- timed (S.runManyInto b ys)
                  print (t,u)
                else return ()
    compareOutput (a,b,n) =
        S.withPtr a n $ \pa ->
            S.withPtr b n $ \pb -> do
                ok <- compareNative pa pb (fromIntegral n)
                unless (ok == 1) (error "output mismatch")
    timed action = do
        replicateM_ 3 action
        a <- getCPUTime
        replicateM_ 20 action
        b <- getCPUTime
        return (fromIntegral (b-a)/20000000 :: Double)
