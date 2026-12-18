{-# LANGUAGE ForeignFunctionInterface #-}

module ValidateResource where

import GGUF.Forward
import GGUF.Backend (ComputeMode(..))
import GGUF.Mapped
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)
import Data.IORef
import Foreign.C.Types (CInt)
import System.Environment (getArgs)

foreign import ccall "mt454_live"
    live :: CInt -> IO CInt

foreign import ccall "mt454_acquired"
    acquired :: CInt -> IO CInt

foreign import ccall "mt454_released"
    released :: CInt -> IO CInt

check :: String -> Bool -> IO ()
check name ok =
    unless ok (ioError (userError name))

snapshot :: IO [CInt]
snapshot = mapM live [0,1,2]

expect :: String -> [CInt] -> IO ()
expect name expected = do
    actual <- snapshot
    check
        (name ++ ": expected " ++ show expected
              ++ ", got " ++ show actual)
        (actual == expected)

totals :: String -> IO ()
totals label = do
    a <- mapM acquired [0,1,2]
    r <- mapM released [0,1,2]
    l <- snapshot

    putStrLn (label ++ "_acquired=" ++ show a)
    putStrLn (label ++ "_released=" ++ show r)
    putStrLn (label ++ "_live=" ++ show l)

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
    check "cycles" (cycles > 0)
    check "capacity" (capacity >= 3)

    let silent _ _ _ = return ()

    expect "startup" [0,0,0]

    withMappedModel path $ \m -> do
        expect "mapping open" [0,0,1]

        -- Discover actual resource counts, rather than
        -- relying on a hardcoded FloatBuffer count.
        active <- withDecoderSession mode m capacity silent $ \s -> do
            counts <- snapshot

            case counts of
                [f,a,k] -> do
                    check "float buffers" (f > 0)
                    check "mapping count" (k == 1)
                    check "activation buffers"
                        (a == if mode == DualInt8Activation
                              then 4 else 0)
                _ -> ioError (userError "invalid counters")

            prefill s [0,1,17]
            expect "decode resource stability" counts

            resetDecoder s
            expect "reset resource stability" counts

            decodeToken s 42
            expect "reuse resource stability" counts

            return counts

        putStrLn ("active_resources=" ++ show active)
        expect "first session closed" [0,0,1]

        -- Normal session lifecycle.
        forM_ [1..cycles] $ \i -> do
            withDecoderSession mode m capacity silent $ \s -> do
                expect "normal session active" active
                prefill s [0,1,17]
                expect "normal decode stable" active

            expect "normal session released" [0,0,1]
            putStrLn ("normal-balanced=" ++ show i)

        -- Exceptional session lifecycle.
        forM_ [1..cycles] $ \i -> do
            armed <- newIORef False
            fired <- newIORef False

            let emit _ _ _ = do
                    enabled <- readIORef armed
                    if enabled
                        then do
                            writeIORef fired True
                            ioError (userError "injected failure")
                        else return ()

            result <- try
                (withDecoderSession mode m capacity emit $ \s -> do
                    expect "exception session active" active
                    decodeToken s 0
                    writeIORef armed True
                    decodeToken s 17)
                :: IO (Either IOException ())

            triggered <- readIORef fired
            check "exception injection" triggered

            case result of
                Left _ -> return ()
                Right _ -> ioError
                    (userError "expected exception")

            expect "exception session released" [0,0,1]
            putStrLn ("exception-balanced=" ++ show i)

        -- Nested sessions must own independent buffers.
        withDecoderSession mode m capacity silent $ \outer -> do
            expect "outer session" active

            decodeToken outer 0

            withDecoderSession mode m capacity silent $ \inner -> do
                let [f,a,k] = active
                expect "nested session" [f*2,a*2,k]
                decodeToken inner 17

            expect "inner released" active
            decodeToken outer 1

        expect "nested sessions released" [0,0,1]

        putStrLn "nested-balanced=PASS"

    expect "mapping released" [0,0,0]

    -- Repeated mapping lifecycle.
    forM_ [1..cycles] $ \i -> do
        withMappedModel path $ \m -> do
            expect "reopened mapping" [0,0,1]

            withDecoderSession mode m capacity silent $ \s ->
                decodeToken s 0

            expect "reopened session released" [0,0,1]

        expect "mapping cycle released" [0,0,0]
        putStrLn ("mapping-balanced=" ++ show i)

    -- Exception unwinding across both resource scopes.
    fired <- newIORef False

    result <- try
        (withMappedModel path $ \m ->
            withDecoderSession mode m capacity silent $ \s -> do
                decodeToken s 0
                writeIORef fired True
                ioError (userError "scope failure"))
        :: IO (Either IOException ())

    triggered <- readIORef fired
    check "scope exception injection" triggered

    case result of
        Left _ -> return ()
        Right _ -> ioError
            (userError "expected scope exception")

    expect "exception mapping released" [0,0,0]

    putStrLn "scope-balanced=PASS"

    a <- mapM acquired [0,1,2]
    r <- mapM released [0,1,2]

    check "final allocation balance" (a == r)

    totals "final"

    putStrLn "M454 EXACT RESOURCE BALANCE: PASS"
