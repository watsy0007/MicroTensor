module TestGGUFModel where
import GGUF
import GGUF.Reader
import GGUF.Model
import GGUF.Layout
import GGUF.Metadata (MetadataEntry(..), MetadataValue(..), MetadataType(Str))
import qualified GGUF.Tensor as T
import Control.Monad (unless, forM_)
import Control.Exception (try, IOException)

check :: Bool -> IO ()
check b = unless b (ioError (userError "model test failed"))

main :: IO ()
main = do
    let path = "build/gguf-fixtures/layout-model.gguf"
    ref <- inspectModel Reference path
    forM_ [Reference,FixedWidth,Buffered,Native] $ \mode -> do
        m <- inspectModel mode path
        check (m == ref)
        check (tensorCount (modelHeader m) == 2 && metadataCount (modelHeader m) == 2)
        check (lookupMetadata "general.architecture" m == Just (MetadataEntry "general.architecture" Str (VString "test")))
        check (lookupMetadata "missing" m == Nothing && lookupTensor "missing" m == Nothing)
        case lookupTensor "a" m of
            Just r -> check (rangeBytes r == 34 && rangeStart r == dataStart (modelLayout m))
            Nothing -> check False
        check (typeStats m == [(T.F32,1,16),(T.Q8_0,1,34)])
        check (modelFileBytes m == dataStart (modelLayout m)+80)
        forM_ ["model-duplicate","overlap","short","unknown"] $ \name -> do
            result <- try (inspectModel mode ("build/gguf-fixtures/layout-" ++ name ++ ".gguf")) :: IO (Either IOException ModelDescriptor)
            case result of
                Left _ -> return ()
                Right _ -> check False
    putStrLn "M4.1.5 GGUF model tests passed"
