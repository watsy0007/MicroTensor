module Runtime.Backend (Preparation, withPrepared, runChecked) where

-- Scoped preparation contract. A frontend chooses its plan and binding types;
-- the backend chooses its prepared execution and owns its resource lifetime.
type Preparation plan bindings prepared result =
    plan -> bindings -> (prepared -> IO result) -> IO result

withPrepared :: Preparation plan bindings prepared result -> plan -> bindings -> (prepared -> IO result) -> IO result
withPrepared prepare plan bindings action = prepare plan bindings action

-- Validate a complete binding before touching a session or allocating buffers.
-- Inspect at most one extra list cell, even for an unbounded input stream.
runChecked :: Int -> [Float] -> IO (Either String [Float]) -> IO (Either String [Float])
runChecked n xs action
    | fits n xs = action
    | otherwise = return (Left "compiled input size mismatch")
  where
    fits 0 [] = True
    fits 0 _ = False
    fits _ [] = False
    fits k (_:rest) = fits (k-1) rest
