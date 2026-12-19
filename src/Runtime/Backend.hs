module Runtime.Backend (Preparation, withPrepared) where

-- Scoped preparation contract. A frontend chooses its plan and binding types;
-- the backend chooses its prepared execution and owns its resource lifetime.
type Preparation plan bindings prepared result =
    plan -> bindings -> (prepared -> IO result) -> IO result

withPrepared :: Preparation plan bindings prepared result -> plan -> bindings -> (prepared -> IO result) -> IO result
withPrepared prepare plan bindings action = prepare plan bindings action
