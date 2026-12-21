module TestTensorHardening where
import Tensor
import StorageCPU
import Control.Monad (unless)
assertEq label a b = unless (a == b) (error (label ++ ": " ++ show a))
main = do
    withBuffer 6 $ \w -> do
        z <- readBuffer w 6
        assertEq "zero initialization" z (replicate 6 0)
        writeBuffer w [1..6]
        case compile graph of
            Left e -> error e
            Right p -> withSessionBindings p [(7,w)] $ \s -> do
                a <- runSession s
                assertEq "external slice transpose" a [3,6,4,7]
                writeBuffer w (replicate 6 0)
                b <- runSession s
                assertEq "resident snapshot" b a
                print (memoryStats p)
    case compileWith [0] dynamic of
        Left e -> error e
        Right p -> withSession p $ \s -> withBuffer 2 $ \b -> do
            writeBuffer b [3,4]
            execute s [InputUpdate 0 0 2 b] b
            x <- readBuffer b 2
            assertEq "transaction" x [-3,-4]
    case compile invalid of
        Left _ -> return ()
        Right _ -> error "invalid slice accepted"
    putStrLn "M1.4 hardening passed"
  where
    graph = do
        w <- external [2,3] 7
        x <- slice 1 1 2 w
        t <- transpose x
        one <- scalar 1
        add t one
    dynamic = input [2] [0,0] >>= neg
    invalid = input [2] [1,2] >>= slice 0 1 2

