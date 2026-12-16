module TestGGUFTensor where
import GGUF
import GGUF.Reader
import GGUF.Tensor
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)
import Data.IORef

check :: Bool -> IO ()
check b = unless b (ioError (userError "tensor test failed"))

parse :: ReaderMode -> String -> IO ([TensorInfo], [Int])
parse mode name = withReaderMode mode ("build/gguf-fixtures/" ++ name ++ ".gguf") $ \r -> do
    h <- readHeader r
    acc <- newIORef []
    scanTensors r (tensorCount h) (\t -> readIORef acc >>= writeIORef acc . (t:))
    ts <- reverse <$> readIORef acc
    bs <- map fromIntegral <$> readBytes r 3
    return (ts,bs)

main :: IO ()
main = do
    let expected = [TensorInfo "weight" [32,3] Q8_0 0, TensorInfo "k" [256,2] Q4_K 128, TensorInfo "norm" [3] F32 416, TensorInfo "future" [1] (Unknown 999) 448]
    check (map tensorBytes expected == [Just 102,Just 288,Just 12,Nothing])
    check (tensorBytes (TensorInfo "large" [maxBound,maxBound] F32 0) == Just (4*(2^64-1)^2))
    n <- read <$> readFile "build/gguf-fixtures/tensor-length.txt" :: IO Int
    forM_ [Reference,FixedWidth,Buffered,Native] $ \mode -> do
        result <- parse mode "tensors"
        check (result == (expected,[69,78,68]))
        forM_ (map ("tensor-bad-" ++) ["rank","zero-rank","zero-dim","bad-row","empty-name","long-name","utf8","nul"] ++ ["tensor-truncated-" ++ show i | i <- [0..n-1]]) $ \name -> do
            resultBad <- try (withReaderMode mode ("build/gguf-fixtures/" ++ name ++ ".gguf") $ \r -> do
                h <- readHeader r
                scanTensors r (tensorCount h) (\_ -> return ())) :: IO (Either IOException ())
            case resultBad of Left _ -> return (); Right _ -> ioError (userError ("accepted " ++ name))
    putStrLn "M4.1.3 GGUF tensor tests passed"
