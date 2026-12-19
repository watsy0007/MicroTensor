{-# LANGUAGE ForeignFunctionInterface #-}
module TestM64 where
import CasesM64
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
import Control.Monad (unless,replicateM_)
import System.Environment (getArgs)
import System.CPUTime (getCPUTime)
import System.IO (hPutStrLn, stderr, hFlush)

traceStage :: String -> IO ()
traceStage msg = do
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
    args <- getArgs
    let names = filter (/= "--bench") args
        selected = filter
            (\(name,_,_,_) -> null names || name `elem` names)
            plans
    unless (not (null selected)) (error "unknown test case")
    mapM_ (check ("--bench" `elem` args)) selected
    putStrLn ("M6.4 GRAPH: " ++ show (length selected) ++ " PASS")
  where
    check bench (name,ref,p@(Plan _ ts _ _ _),row) = do
        let rows = length [() | (RowFused _ _ _ _ _ _ _,_) <- ts]
            reductions = length [() | (Reduced _ _ _ _ _,_) <- ts]
            sizes = map numel (S.outputShapes p)
        traceStage ("BEGIN " ++ name)
        traceStage "PLAN CHECK"
        unless (if row then rows == 1 && reductions == 0 else rows == 0 && reductions == 1) (error (name ++ ": wrong fusion"))
        traceStage "PLAN OK"
        traceStage "NATIVE SESSION BEGIN"
        S.withSession ref $ \a -> do
          traceStage "NATIVE SESSION OK"
          traceStage "GENERATED SESSION BEGIN"
          S.withGeneratedSession prepare p $ \b -> do
            traceStage "GENERATED SESSION OK"
            withBuffers sizes $ \xs -> withBuffers sizes $ \ys -> do
              traceStage "BUFFERS OK"
              traceStage "NATIVE RUN BEGIN"
              S.runManyInto a xs
              traceStage "NATIVE RUN OK"
              traceStage "GENERATED RUN BEGIN"
              S.runManyInto b ys
              traceStage "GENERATED RUN OK"
              traceStage "COMPARE BEGIN"
              mapM_ compareOutput (zip3 xs ys sizes)
              traceStage "COMPARE OK" 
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
