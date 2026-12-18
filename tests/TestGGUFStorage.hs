module TestGGUFStorage where
import GGUF.Storage
import GGUF.Mapped
import GGUF.Tensor
import GGUF.Quant
import Control.Exception (try, IOException)
import Control.Monad (unless, forM_)
import Foreign.Ptr (plusPtr)
import Foreign.Storable (peekElemOff, peekByteOff)
import Data.Word (Word8)

check :: Bool -> IO ()
check b = unless b (ioError (userError "storage test failed"))
reject :: IO () -> IO ()
reject action = do
    r <- try action :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> check False

main :: IO ()
main = do
    resolved <- withMappedModel "build/gguf-fixtures/q8-rows.gguf" $ \m -> do
        r <- resolveTensor m "q8"

        withTensorView m "q8" $ \_ expected ->
            withResolvedTensor r $ \_ actual ->
                check (expected == actual)

        reject (resolveTensor m "missing" >> return ())
        return r

    reject (withResolvedTensor resolved (\_ _ -> return ()))

    forM_ [(F32,1,4),(F16,1,2),(Q8_0,32,34),(Q4_K,256,144)] $ \(ty,n,b) -> do
        let t = TensorInfo "x" [256,2,3,4] ty 0
        case storageLayout t of
            Nothing -> check False
            Just l -> do
                check (rowWidth l == 256 && rowCount l == 24)
                check (blockElements l == n && blockBytes l == b)
                check (storageBytes l == 24 * (256 `div` n) * b)
                check (tensorBytes t == Just (storageBytes l))
    forM_ [[],[0],[31],[32,0],[32,1,1,1,1]] $ \shape ->
        check (storageLayout (TensorInfo "bad" shape Q8_0 0) == Nothing)
    check (storageLayout (TensorInfo "bad" [32] (Unknown 999) 0) == Nothing)
    escaped <- withMappedModel "build/gguf-fixtures/q8-rows.gguf" $ \m -> do
        v <- openStorageView m "q8"
        let l = viewLayout v
        check (rowWidth l == 64 && rowCount l == 2 && rowBytes l == 68 && storageBytes l == 136)
        withStorageBytes v $ \n base -> do
            check (n == 136)
            forM_ [0,1] $ \row -> do
                withRowBytes v row $ \size p -> do
                    check (size == 68 && p == base `plusPtr` fromInteger (row*68))
                forM_ [0,1] $ \block -> withBlockBytes v row block $ \size p -> do
                    check (size == 34 && p == base `plusPtr` fromInteger (row*68+block*34))
                    x <- peekByteOff p 2 :: IO Word8
                    check (x == 240)
        forM_ [-1,2,2^64] $ \i -> do
            reject (withRowBytes v i (\_ _ -> return ()))
            reject (withBlockBytes v 0 i (\_ _ -> return ()))
            reject (withBlockBytes v i 0 (\_ _ -> return ()))
        reject (openStorageView m "missing" >> return ())
        withDequantizedQ8ViewRow v 1 $ \n p -> do
            x <- peekElemOff p 32
            check (n == 64 && x == -64)
        return v
    reject (withStorageBytes escaped (\_ _ -> return ()))
    reject (withRowBytes escaped 0 (\_ _ -> return ()))
    reject (withBlockBytes escaped 0 0 (\_ _ -> return ()))
    reject (withDequantizedQ8ViewRow escaped 0 (\_ _ -> return ()))
    withMappedModel "build/gguf-fixtures/layout-model.gguf" $ \m -> do
        v <- openStorageView m "b"
        check (storageType (viewLayout v) == F32 && rowCount (viewLayout v) == 1)
        withBlockBytes v 0 3 $ \n _ -> check (n == 4)
        reject (withDequantizedQ8ViewRow v 0 (\_ _ -> return ()))
    putStrLn "M4.2.2 storage view tests passed"
