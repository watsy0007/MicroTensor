module TestCompactTokenizer where
import qualified TokenizerReference as R
import qualified Tokenizer as C
import Control.Monad (unless)
main :: IO ()
main = do
    r <- R.loadTokenizer "build/m26-tokenizer.bin" 264
    C.withTokenizer "build/m26-tokenizer.bin" 264 $ \t -> do
        mapM_ (\s -> do
            ids <- C.encode t s
            ref <- C.encodeReference t s
            unless (ids == ref && ids == R.encode r s) (error "encode mismatch")) ["","ab","z","\233","\20320","\128512","a b","abab","  ",concat (replicate 32 "abab "),concat (replicate 16 "a b\20320")]
        mapM_ (\prev -> mapM_ (\i -> do
            s <- C.piece t prev i
            unless (s == R.piece r prev i) (error "piece mismatch")) [0..263]) [1,2,259]
    putStrLn "compact tokenizer parity OK"
