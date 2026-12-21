-- | Construct model tasks with explicit dependencies and effects.
module Runtime.PlanBuilder (Build(..), emit, emitEffect) where
import Tensor (NodeId)
import Runtime.ModelPlan (Task(..))

-- Small initialization-only builder. Tasks are accumulated in reverse order.
newtype Build a b = Build (NodeId -> [Task a] -> Either String (b,NodeId,[Task a]))

instance Functor (Build a) where
    fmap f m = m >>= (return . f)
instance Applicative (Build a) where
    pure x = Build (\i ts -> Right (x,i,ts))
    f <*> x = f >>= \g -> fmap g x
instance Monad (Build a) where
    Build m >>= f = Build (\i ts -> do
        (x,j,us) <- m i ts
        case f x of Build n -> n j us)

emit :: [NodeId] -> a -> Build a NodeId
emit ds action = Build (\i ts -> Right (i,i+1,Task i ds action:ts))

-- Conservatively serialize observable effects within a plan. The reverse
-- task list makes the nearest previous effect the state predecessor.
emitEffect :: [NodeId] -> a -> Build a NodeId
emitEffect ds action = Build (\i ts ->
    Right (i,i+1,EffectTask i (previous ts ++ ds) action:ts))
  where
    previous [] = []
    previous (EffectTask j _ _:_) = [j | not (j `elem` ds)]
    previous (_:rest) = previous rest
