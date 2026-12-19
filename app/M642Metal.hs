{-# LANGUAGE ForeignFunctionInterface #-}
module M642Metal where
import Backend.TransformerMetal
import GGUF.Architecture
import qualified Runtime.Acceptance as A
import qualified Runtime.Benchmark as Bench
import Foreign.Ptr
import Foreign.C.Types
import Foreign.Storable (poke)
import Control.Monad (unless)
import System.Environment (getArgs)

foreign import ccall "mt642_register" register :: P -> CInt -> CInt -> IO CInt
foreign import ccall "mt642_metal" dispatch :: P -> CInt -> CInt -> CInt -> CInt -> B -> B -> B -> B -> B -> B -> IO CInt

select s p buf ptr cp _ = do
    let d = embeddingDim s; k = headDim s; f = feedForwardDim s
        scalar v = do b <- buf 1; q <- ptr b; poke (castPtr q :: Ptr Float) v; return b
        reg kind width = do
            i <- register p kind (fromInteger width)
            unless (i >= 0) (ioError (userError "generated pipeline registration failed"))
            return i
    tmp <- buf (maximum [d,f,heads s*k,kvHeads s*k])
    one <- scalar 1
    eps <- scalar (realToFrac (epsilon s))
    divD <- scalar (fromInteger d)
    divK <- scalar (fromInteger k)
    addId <- reg 0 0
    gateId <- reg 1 0
    normId <- reg 2 d
    headId <- if architecture s == Qwen3 && k /= d then reg 2 k else return normId
    let run pipeline kind width rows divisor x y = do
            rc <- dispatch p pipeline kind (fromInteger width) (fromInteger rows) tmp x y one divisor eps
            unless (rc == 0) (ioError (userError "generated Metal dispatch failed"))
            cp (width*rows) tmp x
        norm width rows e w x = do
            unless (e == epsilon s && (width == d || width == k)) (ioError (userError "unexpected norm parameters"))
            run (if width == d then normId else headId) 2 width rows (if width == d then divD else divK) x w
    return (\n a b -> run addId 0 n 1 one b a, \n -> norm n 1, norm, \n g u -> run gateId 1 n 1 one g u)

main = do
    args <- getArgs
    case args of
        mode:rest | mode `elem` ["native","generated"] -> do
            let open = if mode == "generated" then withMetalSessionKernels select else withMetalSession
            case rest of
                [path,vocab] -> A.runArgs [path,vocab] open
                [path,ctx,count,trials] -> Bench.run path (\m cap -> open m cap (\_ _ -> return ())) (read ctx) (read count) (read trials)
                _ -> error "expected MODEL VOCAB or MODEL CONTEXT COUNT TRIALS"
        _ -> error "expected native/generated ..."
