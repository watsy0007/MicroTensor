module TestCheckpointM2 where
import Checkpoint
import Control.Monad (unless)
main :: IO ()
main = do
    withCheckpoint "build/m24-tied.bin" $ \c w b -> do
        xs <- loadedForward c w b [0,1,0]
        verify xs [5/r,11/r,3/r,11/s,25/s,5/s,5/r,11/r,3/r]
    withCheckpoint "build/m24-untied.bin" $ \c w b -> do
        xs <- loadedForward c w b [0,1]
        verify xs [1/r,2/r,3/r,3/s,4/s,7/s]
    case layout [2,2,1,1,1,3,4] 28 of
        Left _ -> return (); Right _ -> error "accepted truncated checkpoint"
    case layout [2,2,1,0,1,3,4] 28 of
        Left _ -> return (); Right _ -> error "accepted zero heads"
    putStrLn "M2.4 tests passed"
  where
    r=sqrt (2.5+1e-5); s=sqrt (12.5+1e-5)
    verify xs ys = unless (length xs == length ys && and (zipWith (\a b -> abs (a-b)<1e-4) xs ys)) (error (show xs))
