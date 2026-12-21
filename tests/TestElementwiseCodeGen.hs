{-# LANGUAGE ForeignFunctionInterface #-}
module TestElementwiseCodeGen where
import ElementwiseCases
import Compiler.Kernel
import Compiler.C
import qualified StorageCPU as S
import Foreign.C.String (CString, withCString)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peekElemOff)
import Foreign.Marshal.Array (withArray)
import Data.Int (Int64)
import Control.Monad (unless, replicateM_)
import System.Environment (getArgs)
import System.CPUTime (getCPUTime)
import Runtime.Plan

foreign import ccall "mt_m61_find" findKernel :: CString -> IO Int64
foreign import ccall "mt_m61_run" runKernel :: Int64 -> Ptr Float -> Ptr (Ptr Float) -> Int64 -> IO ()

generated :: S.Generated
generated env task out table = do
    k <- either error return (lowerTask env task)
    let Launch n slots _ = k
    i <- withCString (kernelKey k) findKernel
    if i < 0 then error "missing AOT kernel" else return (Just (do ps <- mapM (peekElemOff table) slots; withArray ps (\t -> runKernel i out t (fromIntegral n))))

main :: IO ()
main = do
    args <- getArgs
    mapM_ (check (args == ["--bench"])) plans
    putStrLn "M6.1 CODEGEN: PASS"
  where
    check bench (name,p@(Plan _ ts _ _ _)) = do
        let fused = length [() | (Fused _ _ _,_) <- ts]
        unless (fused > 0) (error "no generated tasks")
        S.withSession p $ \ref -> S.withGeneratedSession generated p $ \gen -> do
            a <- S.runSession ref
            b <- S.runSession gen
            unless (length a == length b && and (zipWith close a b)) (error (name ++ ": mismatch"))
            putStrLn ("OK " ++ name ++ " fused=" ++ show fused)
            if bench then do
                S.withBuffer (length a) $ \dst -> do
                    t <- timed (S.runInto ref dst)
                    u <- timed (S.runInto gen dst)
                    putStrLn ("  interpreter_cpu_s=" ++ show t ++ " generated_cpu_s=" ++ show u)
              else return ()
    close a b = abs (a-b) <= 0.00001 + 0.00001 * abs a
    timed action = do
        replicateM_ 3 action
        a <- getCPUTime
        replicateM_ 20 action
        b <- getCPUTime
        return (fromIntegral (b-a) / 20000000000000 :: Double)
