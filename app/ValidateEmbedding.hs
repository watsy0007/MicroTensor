module ValidateEmbedding where
import GGUF.Architecture (readSpec, embeddingDim, vocabulary)
import GGUF.Mapped (withMappedModel, mappedDescriptor)
import GGUF.Storage
import GGUF.Operations
import Control.Monad (unless, forM_)
import Foreign.Storable (peekElemOff, pokeElemOff)
import System.Environment (getArgs)

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path] -> withMappedModel path $ \m -> do
            s <- readSpec (mappedDescriptor m)
            v <- openStorageView m "token_embd.weight"
            let l = viewLayout v
                d = embeddingDim s
                n = vocabulary s
            unless (rowWidth l == d && rowCount l == n) (ioError (userError "embedding shape mismatch"))
            putStrLn ("row_bytes=" ++ show (rowBytes l))
            withFloatBuffer (d+1) $ \buf -> do
                withBufferPtr buf $ \p -> pokeElemOff p (fromInteger d) 123
                forM_ [0,n `div` 2,n-1,0] $ \i -> do
                    embeddingLookup v i buf
                    withBufferPtr buf $ \p -> do
                        xs <- mapM (peekElemOff p) [0..fromInteger d-1]
                        guardValue <- peekElemOff p (fromInteger d)
                        unless (guardValue == 123 && all (\x -> not (isNaN x || isInfinite x)) xs) (ioError (userError "invalid embedding output"))
                        putStrLn ("row=" ++ show i ++ " " ++ show xs)
        _ -> ioError (userError "usage: validate-embedding MODEL.gguf")
