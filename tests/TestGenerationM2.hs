module TestGenerationM2 where
import Tokenizer
import Sampler
import Control.Monad (unless)
check name ok = unless ok (error name) >> putStrLn ("OK "++name)
main :: IO ()
main = do
    t <- loadTokenizer "build/m26-tokenizer.bin" 264
    check "empty prompt" (encode t "" == [1])
    check "BPE merge" (encode t "ab" == [1,263])
    check "leading space" (piece t 1 263 == "ab")
    check "byte fallback" (encode t "z" == [1,259,125] && piece t 259 125 == "z")
    check "UTF8 fallback" (encode t "\233" == [1,259,198,172])
    check "EOS" (piece t 4 2 == "")
    check "greedy" (sample (Sampling 0 0 1) 7 [1,4,2] == (1,7))
    check "top k" (fst (sample (Sampling 1 1 1) 7 [1,4,2]) == 1)
    check "top p" (fst (sample (Sampling 1 0 0.01) 7 [1,4,2]) == 1)
    check "seed" (snd (sample (Sampling 1 0 1) 1 [0,0]) == 16807)
    putStrLn "M2.6 tests passed"
