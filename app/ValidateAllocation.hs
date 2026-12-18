module ValidateAllocation where

import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped

import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)
import Data.IORef
import System.Environment (getArgs)

check :: String -> Bool -> IO ()
check name ok =
    unless ok (ioError (userError name))

main :: IO ()
main = do
    args <- getArgs
    case args of
        [path, mode, cycles, capacity] -> do
            check "invalid mode"
                (mode == "float" || mode == "dual")

            let cm = if mode == "dual"
                     then DualInt8Activation
                     else FloatActivation

            run path cm (read cycles) (read capacity)

        _ -> ioError
            (userError "expected MODEL MODE CYCLES CAPACITY")

run :: FilePath -> ComputeMode -> Integer -> Integer -> IO ()
run path mode cycles capacity = do
    check "invalid cycles" (cycles > 0)
    check "invalid capacity" (capacity >= 3)

    let silent _ _ _ = return ()

    -- Repeated sessions under one mapping.
    withMappedModel path $ \m -> do
        forM_ [1..cycles] $ \i -> do
            withDecoderSession mode m capacity silent $ \s -> do
                prefill s [0,1,17]
                resetDecoder s
                decodeToken s 42

                p <- decoderPosition s
                check "normal position" (p == 1)

            putStrLn ("normal-session=" ++ show i)

        -- Repeated exceptional session exits.
        forM_ [1..cycles] $ \i -> do
            armed <- newIORef False
            triggered <- newIORef False

            let emit _ _ _ = do
                    active <- readIORef armed
                    if active
                        then do
                            writeIORef triggered True
                            ioError (userError "injected failure")
                        else return ()

            result <- try
                (withDecoderSession mode m capacity emit $ \s -> do
                    decodeToken s 0
                    writeIORef armed True
                    decodeToken s 17)
                :: IO (Either IOException ())

            fired <- readIORef triggered
            check "callback was not reached" fired

            case result of
                Left _ -> return ()
                Right _ -> ioError
                    (userError "expected injected failure")

            putStrLn ("exception-session=" ++ show i)

        -- Verify that the mapping remains usable.
        withDecoderSession mode m capacity silent $ \s -> do
            prefill s [0,1,17]
            p <- decoderPosition s
            check "recovery position" (p == 3)

    -- Repeated mapping acquisition and release.
    forM_ [1..cycles] $ \i -> do
        withMappedModel path $ \m ->
            withDecoderSession mode m capacity silent $ \s ->
                decodeToken s 0

        putStrLn ("mapping-cycle=" ++ show i)

    putStrLn ("cycles=" ++ show cycles)
    putStrLn ("capacity=" ++ show capacity)
    putStrLn "M454 ALLOCATION STRESS: PASS"
