module TestStorageBindings where
import Tensor
import StorageCPU
import qualified Expr as E
import Control.Monad (unless)
main = case compileWith [0] graph of
    Left e -> error e
    Right p -> withSession p $ \s -> withBuffer 2 $ \b -> do
        a <- runSession s
        unless (a == [14,32]) (error "initial")
        writeBuffer b [2,3]
        updateSlot s 0 0 2 b
        runInto s b
        x <- readBuffer b 2
        unless (x == [17,41]) (error (show x))
        y <- runSession s
        unless (y == x) (error "persistent")
        putStrLn "M1.3 storage passed"
  where graph = do
            x <- input [1,3] [1,2,3]
            w <- input [2,3] [1..6]
            wt <- transpose w
            y <- matmul x wt
            E.lower (E.Ref y + 0)
