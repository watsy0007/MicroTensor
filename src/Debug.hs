module Debug (inspect, eval, preview, ir) where

import Tensor
import CPU

-- Inspect output shape and graph size.
inspect :: Graph Tensor -> IO ()
inspect g = case runStorageGraph g of 
    Left e -> putStrLn e
    Right (t, ns) -> do
        putStrLn ("Shape: " ++ show (shape t))
        putStrLn ("Elements: " ++ show (numel (shape t)))
        putStrLn ("Nodes: " ++ show (length ns))

-- Print the intermediate representation.
ir :: Graph Tensor -> IO ()
ir g = case runStorageGraph g of
    Left e -> putStrLn e
    Right (t, ns) -> do
        mapM_ print ns
        putStrLn ("Output: " ++ show t)

-- Evaluate and print the complete result.
eval :: Graph Tensor -> IO ()
eval g = case runGraph g of
    Left e -> putStrLn e
    Right (t, _) -> do
        result <- runCPU g
        case result of
            Left e -> putStrLn e
            Right xs -> do
                putStrLn ("Tensor " ++ show (shape t))
                print xs

-- Limit the number of displayed elements.
preview :: Int -> Graph Tensor -> IO ()
preview n g = case runGraph g of
    Left e -> putStrLn e
    Right (t, _) -> do
        result <- runCPU g
        case result of
            Left e -> putStrLn e
            Right xs -> do
                putStrLn ("Tensor " ++ show (shape t))
                print (take n xs)
                if length xs > n
                    then putStrLn "..."
                    else return ()
