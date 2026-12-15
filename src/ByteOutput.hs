{-# LANGUAGE ForeignFunctionInterface #-}

module ByteOutput (putBytes) where

import Data.Char (ord)
import Data.Int (Int64)
import Control.Monad (unless)

foreign import ccall "mt_put_byte"
    c_putchar :: Int64 -> IO Int64

foreign import ccall "mt_flush_stdout"
    c_flush :: IO Int64

putBytes :: String -> IO ()
putBytes [] = return ()
putBytes xs = do
    unless (all ((<= 255) . ord) xs) $
        error "putBytes: invalid byte"

    mapM_ emit xs

    r <- c_flush
    unless (r == 0) $
        error "putBytes: flush failed"
  where
    emit c = do
        r <- c_putchar (fromIntegral (ord c))
        unless (r == 0) $
            error "putBytes: write failed"
