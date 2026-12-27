{-# LANGUAGE ForeignFunctionInterface #-}
-- | Resolve linked kernels by structural key, independent of table order.
module Compiler.GeneratedCPU (prepare, linked) where

import Compiler.Kernel
import Compiler.C (kernelKey)
import qualified StorageCPU as S
import Foreign.C.String (CString,withCString)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peekElemOff)
import Foreign.Marshal.Array (withArray)
import Data.Int (Int64)
import Control.Monad (unless)

foreign import ccall "mt_m61_find" findKernel :: CString -> IO Int64
foreign import ccall "mt_m61_run" runKernel :: Int64 -> Ptr Float -> Ptr (Ptr Float) -> Int64 -> IO ()

linked :: [Launch] -> IO Bool
linked [] = return True
linked (k:ks) = do
    i <- withCString (kernelKey k) findKernel
    if i < 0 then return False else linked ks

prepare :: S.Generated
prepare env task out table = do
    k@(Launch n slots _) <- either error return (lowerTask env task)
    i <- withCString (kernelKey k) findKernel
    unless (i >= 0) (error "missing AOT kernel")
    ps <- mapM (peekElemOff table) slots
    return (Just (withArray ps (\t -> runKernel i out t (fromIntegral n))))
