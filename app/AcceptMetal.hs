module AcceptMetal where
import qualified Runtime.Acceptance as A
import Backend.TransformerMetal (withMetalSession)
main :: IO ()
main = A.run withMetalSession
