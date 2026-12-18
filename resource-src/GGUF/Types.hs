module GGUF.Types (GGUFHeader(..)) where
import Data.Word (Word32, Word64)

data GGUFHeader = GGUFHeader
    { ggufVersion :: Word32
    , tensorCount :: Word64
    , metadataCount :: Word64
    } deriving (Eq, Show)
