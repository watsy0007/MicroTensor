-- | Balanced index for a fixed set of graph or plan node IDs.
module NodeIndex (Index, index, findIndex, replace) where

data Index a = Empty | Branch Int a (Index a) (Index a)

-- Keys must be strictly increasing. Gaps are allowed.
index :: [(Int,a)] -> Index a
index xs = fst (build (length xs) xs)
  where
    build 0 ys = (Empty,ys)
    build n ys =
        let half = n `div` 2
            (l,(k,v):zs) = build half ys
            (r,rest) = build (n-half-1) zs
        in (Branch k v l r,rest)

findIndex :: Int -> Index a -> Maybe a
findIndex _ Empty = Nothing
findIndex k (Branch i v l r)
    | k == i = Just v
    | k < i = findIndex k l
    | otherwise = findIndex k r

-- Update an existing slot, forcing only the copied path.
replace :: Int -> a -> Index a -> Index a
replace _ _ Empty = error "NodeIndex.replace: missing key"
replace k x (Branch i v l r)
    | k == i = Branch i x l r
    | k < i = let t = replace k x l in t `seq` Branch i v t r
    | otherwise = let t = replace k x r in t `seq` Branch i v l t
