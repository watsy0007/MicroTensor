module TestReferencePrefill where
import Checkpoint
import KVCache
import Llama
import Control.Monad (unless)
import Control.Exception (try, SomeException)
reject io = do
    r <- try (io >> return ()) :: IO (Either SomeException ())
    case r of Left _ -> return (); Right _ -> error "expected failure"
main :: IO ()
main = do
    mapM_ test ["build/m25-1.bin","build/m25-2.bin","build/m25-4.bin"]
    putStrLn "M3.6.1 prefill tests passed"
  where
    test path = withCheckpoint path $ \c w bs -> withMultiDecoder c w bs $ \d -> do
        let n = contextLength c; l = layerCount c; count = 2*l+1
            ids = take n (cycle [1,3,2])
            other = take n (cycle [4,0,2])
            check label ok = unless ok (error label)
            verify xs = do
                reset d
                expected <- mapM (decode d) xs
                reset d
                before <- planStats d
                sb <- sessionStats d
                reject (prefillToken d (-1))
                position d >>= check "invalid token changed position" . (==0)
                mapM_ (prefillToken d) (init xs)
                position d >>= check "prefill position" . (==n-1)
                actual <- decode d (last xs)
                check "prefill logits mismatch" (actual == last expected)
                reject (prefillToken d 1)
                position d >>= check "overflow changed position" . (==n)
                after <- planStats d
                sa <- sessionStats d
                let executions = (n-1)*2*l+count
                check "plan stats" (after == before {planExecuteCount = planExecuteCount before + executions})
                check "session stats" (sa == sb {persistentExecutions = persistentExecutions sb + executions})
        verify ids
        verify other
        reset d
        mapM_ (prefillToken d) ids
        position d >>= check "full prefill position" . (==n)
        reject (decode d 1)
        putStrLn ("OK M3.6.1 "++path)
