module TestGGUFHeader where
import GGUF
import GGUF.Reader
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)

fixture :: String -> FilePath
fixture name = "build/gguf-fixtures/" ++ name

check :: String -> Bool -> IO ()
check label ok = unless ok (error ("FAIL: " ++ label))

reject :: String -> IO a -> IO ()
reject label action = do
    result <- try (action >> return ()) :: IO (Either IOException ())
    case result of
        Left _ -> return ()
        Right _ -> error ("FAIL: accepted " ++ label)

main :: IO ()
main = do
    (h, size) <- inspectHeader (fixture "empty.gguf")
    check "empty header" (h == GGUFHeader 3 0 0 && size == 24)
    (large, _) <- inspectHeader (fixture "counts.gguf")
    check "unsigned 64-bit counts" (large == GGUFHeader 3 0x0123456789abcdef 0xffffffffffffffff)
    withReader (fixture "body.gguf") $ \r -> do
        h2 <- readHeader r
        pos <- position r
        check "header cursor" (pos == 24 && h2 == GGUFHeader 3 1 2)
        b <- readU8 r
        check "body untouched" (b == 0xab)
        reject "EOF" (readU8 r)
    withReader (fixture "scalars.bin") $ \r -> do
        a <- readU8 r
        b <- readU16 r
        c <- readU32 r
        d <- readU64 r
        pos <- position r
        check "scalar endian" (a == 0xab && b == 0xcdef && c == 0x89abcdef && d == 0xfedcba9876543210 && pos == 15)
    withReader (fixture "scalars.bin") $ \r -> do
        reject "negative read" (readBytes r (-1))
    withReader (fixture "scalars.bin") $ \r -> do
        reject "oversized small read" (readBytes r 9)
    forM_ (["bad-magic.gguf", "big-endian.gguf"] ++
           map (\v -> "version-" ++ show v ++ ".gguf") ([0,1,2,4,4294967295] :: [Integer]) ++
           map (\n -> "truncated-" ++ show n ++ ".gguf") ([0..23] :: [Int])) $ \name ->
        reject name (inspectHeader (fixture name))
    putStrLn "M4.1.1 GGUF header tests passed"
