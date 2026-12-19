module AcceptCPU where
import qualified Runtime.Acceptance as A
import GGUF.Forward (withDecoderSessionLogged)
import GGUF.Backend (ComputeMode(FloatActivation))
import GGUF.Operations (withBufferPtr)
import Data.List (isSuffixOf)
import Control.Monad (when)
main :: IO ()
main = A.run $ \m cap emit ->
    withDecoderSessionLogged (\_ -> return ()) FloatActivation m cap $ \name n b ->
        when ("_logits" `isSuffixOf` name) (withBufferPtr b (emit n))
