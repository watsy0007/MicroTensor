{-# LANGUAGE ForeignFunctionInterface #-}
module GenerateMetal where


import System.Environment (lookupEnv)
import System.IO (stderr, hPutStrLn)

import Runtime.GenerationCLI (bad, runCLI)
import qualified Backend.GeneratedMetal as G
import Backend.TransformerMetal (withMetalSession, withMetalSessionKernels)

main :: IO ()
main = runCLI "--backend" "metal" select
  where
    select "metal" = Just prepare
    select _ = Nothing

prepare m cap emit action = do
    hPutStrLn stderr "backend=metal"
    choice <- lookupEnv "MT_KERNELS"
    open <- case choice of
        Nothing -> return withMetalSession
        Just "native" -> return withMetalSession
        Just "generated" -> return (withMetalSessionKernels G.select)
        _ -> bad "invalid MT_KERNELS (native/generated)"
    hPutStrLn stderr ("kernels=" ++ maybe "native" id choice)
    open m cap emit action
