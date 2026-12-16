{-# LANGUAGE ForeignFunctionInterface #-}
module GGUF.Native (scanWindow) where
import Data.Int (Int64)
import Data.Word (Word8)
import Foreign.Ptr (Ptr)
foreign import ccall "mt_gguf_scan_strings" scanWindow :: Ptr Word8 -> Int64 -> Int64 -> IO Int64
