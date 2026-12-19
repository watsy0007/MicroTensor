{-# LANGUAGE ForeignFunctionInterface #-}
module MetalSmoke where
import Foreign.C.Types (CInt)
foreign import ccall "mt_metal_smoke" smoke :: IO CInt
main :: IO ()
main = do
    status <- smoke
    if status == 0 then putStrLn "M5.0 METAL: PASS" else error "M5.0 METAL: FAIL"
