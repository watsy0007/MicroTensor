module TestUTF8 where
import ByteOutput
main :: IO ()
main = mapM_ (putBytes . (:[]) . toEnum) [228,189,160,240,159,152,128]
