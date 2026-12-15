module TestUTF8 where

import ByteOutput

main :: IO ()
main = do
    putBytes (map toEnum [228])
    putBytes (map toEnum [189])
    putBytes (map toEnum [160])
