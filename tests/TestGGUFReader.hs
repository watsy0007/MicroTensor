module TestGGUFReader where
import GGUF.Reader
import Control.Monad (forM_, unless)
import Control.Exception (try, IOException)
import Data.Word

check :: String -> Bool -> IO ()
check s b = unless b (error ("FAIL: " ++ s))

main :: IO ()
main = do
    forM_ [Reference,FixedWidth,Buffered,Native] $ \mode -> do
        withReaderMode mode "build/gguf-fixtures/reader-window.bin" $ \r -> do
            b <- readU8 r
            check "first byte" (b == 0)
            skipBytes r 65532
            w <- readU64 r
            let expected = sum [fromIntegral ((65533+i) `mod` 251) * 256^i | i <- [0..7]] :: Word64
            check "cross window" (w == expected)
            skipBytes r 65539
            xs <- readBytes r 1
            check "last byte" (xs == [fromIntegral (131080 `mod` 251)])
            p <- position r
            check "EOF cursor" (p == 131081)
            z <- readBytes r 0
            check "zero read" (null z)
            e <- try (readU8 r) :: IO (Either IOException Word8)
            case e of Left _ -> return (); Right _ -> error "accepted EOF"
        withReaderMode mode "build/gguf-fixtures/reader-window.bin" $ \r -> do
            e <- try (skipBytes r 131082) :: IO (Either IOException ())
            case e of Left _ -> return (); Right _ -> error "accepted oversized skip"
    putStrLn "M4.1.2.1 reader tests passed"
