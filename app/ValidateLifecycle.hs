module ValidateLifecycle where

import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped
import GGUF.Storage

import Control.Monad (unless)
import Control.Exception (try, IOException)
import Data.IORef
import System.Environment (getArgs)

check :: String -> Bool -> IO ()
check name ok =
    unless ok (ioError (userError name))

reject :: String -> IO () -> IO ()
reject name action = do
    result <- try action :: IO (Either IOException ())
    case result of
        Left _ -> putStrLn (name ++ ": PASS")
        Right _ -> ioError
            (userError (name ++ ": expected rejection"))

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path, mode] -> do
            check "mode" (mode == "float" || mode == "dual")
            let cm = if mode == "dual"
                     then DualInt8Activation
                     else FloatActivation
            run path cm
        _ -> ioError (userError "expected MODEL MODE")

run :: FilePath -> ComputeMode -> IO ()
run path mode = do
    let silent _ _ _ = return ()

    -- 1. Normal session close.
    escaped <- withMappedModel path $ \m ->
        withDecoderSession mode m 8 silent $ \s -> do
            prefill s [0,1,17]
            p <- decoderPosition s
            check "initial position" (p == 3)
            return s

    reject "closed-position"
        (decoderPosition escaped >> return ())

    reject "closed-decode"
        (decodeToken escaped 0)

    reject "closed-prefill"
        (prefill escaped [0])

    reject "closed-empty-prefill"
        (prefill escaped [])

    reject "closed-reset"
        (resetDecoder escaped)

    -- 2. ResolvedTensor and StorageView escape.
    (closedModel, resolved, storage) <-
        withMappedModel path $ \m -> do
            r <- resolveTensor m "token_embd.weight"
            v <- openStorageView m "token_embd.weight"

            withResolvedTensor r $ \_ _ -> return ()
            withStorageBytes v $ \_ _ -> return ()

            return (m,r,v)

    reject "closed-resolve"
        (resolveTensor closedModel "token_embd.weight"
            >> return ())

    reject "closed-resolved-borrow"
        (withResolvedTensor resolved $ \_ _ -> return ())

    reject "closed-storage-borrow"
        (withStorageBytes storage $ \_ _ -> return ())

    reject "closed-row-borrow"
        (withRowBytes storage 0 $ \_ _ -> return ())

    reject "closed-block-borrow"
        (withBlockBytes storage 0 0 $ \_ _ -> return ())

    reject "closed-model-session"
        (withDecoderSession mode closedModel 8 silent
            $ \_ -> return ())

    -- 3. Callback exception during token execution.
    withMappedModel path $ \m -> do
        armed <- newIORef False

        let emit _ _ _ = do
                failNow <- readIORef armed
                if failNow
                    then ioError (userError "injected callback failure")
                    else return ()

        withDecoderSession mode m 8 emit $ \s -> do
            decodeToken s 0

            p <- decoderPosition s
            check "position before failure" (p == 1)

            writeIORef armed True

            reject "injected-callback-exception"
                (decodeToken s 17)

            writeIORef armed False

            reject "poisoned-position"
                (decoderPosition s >> return ())

            reject "poisoned-decode"
                (decodeToken s 1)

            reject "poisoned-prefill"
                (prefill s [1,2])

            reject "poisoned-reset"
                (resetDecoder s)

        -- Mapping remains usable after failed session.
        withDecoderSession mode m 8 silent $ \s -> do
            prefill s [0,1,17]
            p <- decoderPosition s
            check "fresh session position" (p == 3)

        putStrLn "fresh-session-after-failure: PASS"

    -- 4. Exception unwinding through session scope.
    ref <- newIORef Nothing

    reject "session-scope-exception" $
        withMappedModel path $ \m ->
            withDecoderSession mode m 8 silent $ \s -> do
                writeIORef ref (Just s)
                decodeToken s 0
                ioError (userError "injected scope failure")

    saved <- readIORef ref

    case saved of
        Nothing -> ioError (userError "missing escaped session")
        Just s -> reject "exception-closed-session"
            (decodeToken s 1)

    putStrLn "M454 LIFECYCLE: PASS"
