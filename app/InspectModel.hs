module InspectModel where
import Checkpoint
import System.Environment (getArgs)
import Llama (vocabSize)
import Data.List (foldl')

main :: IO ()
main = do
    args <- getArgs
    case args of
        path:ids@(_:_) -> withCheckpoint path $ \c w b -> do
            print c
            xs <- loadedForward c w b (map read ids)
            let lastRow=drop (length xs-vocabSize c) xs
                best=foldl' (\a@(_,x) b@(_,y) -> if y>x then b else a) (0,head lastRow) (zip [0::Int ..] lastRow)
            print (take 10 lastRow)
            print best
        _ -> error "usage: inspect-model checkpoint.bin token-id ..."
