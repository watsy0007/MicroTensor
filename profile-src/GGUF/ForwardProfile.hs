{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.ForwardProfile (timed, reset, report) where
import Data.Int (Int64)
foreign import ccall "mt_fp_begin" begin :: IO Int64
foreign import ccall "mt_fp_end" finish :: Int64 -> Int64 -> IO Int64
foreign import ccall "mt_fp_get" get :: Int64 -> Int64 -> IO Int64
foreign import ccall "mt_fp_reset" reset :: IO ()
timed :: Int64 -> IO a -> IO a
timed stage action = do
    a <- begin
    x <- action
    r <- finish stage a
    if r == 0 then return x else ioError (userError "profile clock failure")
report :: IO ()
report = mapM_ one (zip [0..] ["process_scope","token_loop","storage_lookup","embedding","norm_read","copy","norm","layer_matvec","rope","attention","residual","swiglu","output_matvec","quantize","forward_scope","prepared_layers"])
  where
    one (i,name) = do
        ns <- get i 0
        n <- get i 1
        putStrLn ("profile=" ++ name ++ "," ++ show n ++ "," ++ show ns)
