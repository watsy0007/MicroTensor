module TestPrefillContract (testPrefillContract) where
import Runtime.Session
import Data.IORef
import Control.Monad (unless)
import Control.Exception (try, IOException)

check msg ok = unless ok (ioError (userError msg))
reject action = do
    r <- try action :: IO (Either IOException ())
    case r of
        Left _ -> return ()
        Right _ -> check "expected rejection" False

testPrefillContract :: IO ()
testPrefillContract = do
    testChunks
    calls <- newIORef []
    steps <- newIORef []
    saved <- newIORef Nothing
    let step p t = modifyIORef steps (++ [(p,t)])
        batch mode p ts = do
            modifyIORef calls (++ [(mode,p,ts)])
            unless (ts /= [9]) (ioError (userError "injected batch failure"))
        pos s n = decoderPosition s >>= check "batch position" . (== n)
    withBatchDecoderState 5 10 step batch (return []) $ \s -> do
        writeIORef saved (Just s)
        prefill s []
        reject (prefill s [1,10])
        reject (prefill s [0,1,2,3,4,5])
        pos s 0
        readIORef calls >>= check "invalid batch dispatched" . null
        decodeToken s 2
        prefill s [3,4]
        prefillWith LastLogits s [5,6]
        pos s 5
        readIORef calls >>= check "batch dispatch" . (== [(AllLogits,1,[3,4]),(LastLogits,3,[5,6])])
        reject (prefill s [0])
        resetDecoder s
        pos s 0
        reject (prefill s [9])
        reject (decoderPosition s >> return ())
        reject (resetDecoder s)
        reject (prefill s [])
    readIORef saved >>= maybe (check "missing session" False) (\s -> reject (prefill s []))
    withDecoderState 5 10 step $ \s -> do
        prefill s [7,8]
        prefillWith LastLogits s [9]
        pos s 3
    readIORef steps >>= check "legacy fallback" . (== [(0,2),(0,7),(1,8),(2,9)])
    selected <- newIORef []
    let record want p t = modifyIORef selected (++ [(want,p,t)])
    selectiveBatch record AllLogits 2 [3,4]
    selectiveBatch record LastLogits 4 [5,6,7]
    selectiveBatch record LastLogits 7 [8]
    selectiveBatch record LastLogits 8 []
    readIORef selected >>= check "selective logits schedule" . (== [(True,2,3),(True,3,4),(False,4,5),(False,5,6),(True,6,7),(True,7,8)])
    putStrLn "PREFILL CONTRACT: PASS"

testChunks :: IO ()
testChunks = do
    let verify width n mode = do
            chunks <- newIORef []
            let tokens = take n [10..]
                slots = [0..width-1] :: [Int]
                record rows = modifyIORef chunks (++ [rows])
                expected = [PrefillRow (5+toInteger i) t (i `mod` width)
                            (mode == AllLogits || i == n-1) | (i,t) <- zip [0..] tokens]
            prefillChunks slots record mode 5 tokens
            seen <- readIORef chunks
            check "prefill row order or output selection" (concat seen == expected)
            check "prefill chunk sizes" (map length seen == [min width (n-i) | i <- [0,width..n-1]])
    mapM_ (\(w,n,m) -> verify w n m)
        [(w,n,m) | w <- [1,8,32], n <- [0,1,3,4,7,8,9,31,32,33,64,65], m <- [AllLogits,LastLogits]]
    reject (prefillChunks [] (\_ -> return ()) LastLogits 0 [1])
    calls <- newIORef (0 :: Int)
    let failSecond _ = do
            modifyIORef calls (+1)
            i <- readIORef calls
            check "injected chunk failure" (i /= 2)
        batch = prefillChunks [(),()] failSecond
    withBatchDecoderState 8 10 (\_ _ -> return ()) batch (return []) $ \s -> do
        reject (prefillWith LastLogits s [1,2,3,4,5])
        readIORef calls >>= check "dispatched past failure" . (== 2)
        reject (decoderPosition s >> return ())
    putStrLn "M11.7 PREFILL CHUNKS: PASS"
