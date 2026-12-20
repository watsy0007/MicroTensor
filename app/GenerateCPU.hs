{-# LANGUAGE ForeignFunctionInterface #-}
module GenerateCPU where

import GGUF.Backend (ComputeMode(..))
import qualified Backend.TransformerCPU as CPU
import GGUF.Operations

import Control.Monad (unless, when)
import Data.List (isSuffixOf)
import System.Environment (lookupEnv)
import System.IO (stderr, hPutStrLn)

import Runtime.GenerationCLI (bad, runCLI)
import qualified Backend.GeneratedCPU as G

main :: IO ()
main = runCLI "--mode" "float|dual" select
  where
    select "float" = Just (prepare FloatActivation)
    select "dual" = Just (prepare DualInt8Activation)
    select _ = Nothing

prepare mode m cap emit action = do
    choice <- lookupEnv "MT_KERNELS"
    open <- case choice of
        Nothing -> return CPU.withSession
        Just "native" -> return CPU.withSession
        Just "generated" -> return (CPU.withSessionKernels G.select)
        _ -> bad "invalid MT_KERNELS (native/generated)"
    hPutStrLn stderr ("kernels=" ++ maybe "native" id choice)
    open (hPutStrLn stderr) mode CPU.StrictPrecision False m cap trace action
  where
    trace name n b = when ("_logits" `isSuffixOf` name) $ do
        unless (n <= bufferCapacity b) (bad "invalid logits buffer")
        withBufferPtr b (emit n)
