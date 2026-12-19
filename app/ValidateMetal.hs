module ValidateMetal where

import Runtime.Metal
import Control.Monad
import Foreign.C.Types
import Foreign.Storable

validate :: Metal -> IO ()
validate ctx =
    withBuffer ctx bytes $ \buf -> do
        p <- bufferData buf

        forM_ [0 .. n - 1] $ \i ->
            pokeElemOff p i (fromIntegral i :: CFloat)

        addOne ctx buf (fromIntegral n) 1

        forM_ [0 .. n - 1] $ \i -> do
            x <- peekElemOff p i
            unless (x == fromIntegral (i + 1)) $
                error "Single dispatch mismatch"

        putStrLn "MICROHS SHARED BUFFER: PASS"

        addOne ctx buf (fromIntegral n) 10

        forM_ [0 .. n - 1] $ \i -> do
            x <- peekElemOff p i
            unless (x == fromIntegral (i + 11)) $
                error "Batch dispatch mismatch"

        putStrLn "MICROHS BATCH DISPATCH: PASS"

  where
    n = 1024 :: Int
    bytes = fromIntegral
        (n * sizeOf (0 :: CFloat))

main :: IO ()
main = do
    withMetal $ \ctx -> do
        validate ctx

        replicateM_ 100 $
            withBuffer ctx 4096 $ \buf -> do
                p <- bufferData buf
                pokeElemOff p 0 (0 :: CFloat)
                addOne ctx buf 1 1

                x <- peekElemOff p 0
                unless (x == 1) $
                    error "Buffer lifecycle mismatch"

    putStrLn "MICROHS RESOURCE LIFECYCLE: PASS"
    putStrLn "M5.1.1 METAL: PASS"
