{-# LANGUAGE ForeignFunctionInterface #-}

module Runtime.Metal
    ( Metal
    , Buffer
    , withMetal
    , withBuffer
    , bufferData
    , addOne
    ) where

import Control.Exception (bracket)
import Foreign.Ptr
import Foreign.C.Types

data MetalContext
data MetalBuffer

type Metal  = Ptr MetalContext
type Buffer = Ptr MetalBuffer

foreign import ccall "mt_metal_create"
    create :: IO Metal

foreign import ccall "mt_metal_destroy"
    destroy :: Metal -> IO ()

foreign import ccall "mt_metal_buffer_alloc"
    alloc :: Metal -> CSize -> IO Buffer

foreign import ccall "mt_metal_buffer_free"
    release :: Buffer -> IO ()

foreign import ccall "mt_metal_buffer_data"
    bufferData :: Buffer -> IO (Ptr CFloat)

foreign import ccall "mt_metal_add_one"
    dispatch :: Metal -> Buffer
             -> CSize -> CUInt -> IO CInt

checked :: String -> IO (Ptr a) -> IO (Ptr a)
checked name action = do
    p <- action
    if p == nullPtr
        then ioError (userError name)
        else pure p

withMetal :: (Metal -> IO a) -> IO a
withMetal =
    bracket
        (checked "Metal context creation failed" create)
        destroy

withBuffer :: Metal -> CSize -> (Buffer -> IO a) -> IO a
withBuffer ctx bytes =
    bracket
        (checked "Metal buffer allocation failed"
            (alloc ctx bytes))
        release

addOne :: Metal -> Buffer -> CSize -> CUInt -> IO ()
addOne ctx buf count repeats = do
    status <- dispatch ctx buf count repeats
    if status == 0
        then pure ()
        else ioError (userError "Metal dispatch failed")
