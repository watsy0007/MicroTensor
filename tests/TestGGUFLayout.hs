module TestGGUFLayout where
import GGUF.Reader
import GGUF.Layout
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)

check :: Bool -> IO ()
check b = unless b (ioError (userError "layout test failed"))

parse :: ReaderMode -> String -> IO Layout
parse mode name = withReaderMode mode ("build/gguf-fixtures/layout-" ++ name ++ ".gguf") readLayout

main :: IO ()
main = do
    forM_ [Reference,FixedWidth,Buffered,Native] $ \mode -> do
        l <- parse mode "valid"
        check (alignment l == 32 && payloadBytes l == 50 && gapBytes l == 30 && trailingBytes l == 0)
        check (map rangeStart (ranges l) == [dataStart l,dataStart l+64])
        c <- parse mode "custom"
        check (alignment c == 64 && dataStart c `mod` 64 == 0 && payloadBytes c == 50)
        t <- parse mode "trailing"
        check (trailingBytes t == 16)
        forM_ ["overlap","duplicate","unaligned","short","unknown","huge-offset","bad-align","bad-type","duplicate-align"] $ \name -> do
            result <- try (parse mode name) :: IO (Either IOException Layout)
            case result of
                Left _ -> return ()
                Right _ -> ioError (userError ("accepted " ++ name))
    putStrLn "M4.1.4 GGUF layout tests passed"
