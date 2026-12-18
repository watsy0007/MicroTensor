#!/usr/bin/env python3
"""Generate an instrumented source tree; never edit normal sources."""
from pathlib import Path
import shutil

root = Path('build/forward-profile-src')
if root.exists(): shutil.rmtree(root)
root.mkdir(parents=True)
shutil.copytree('src', root, dirs_exist_ok=True)
shutil.copytree('profile-src', root, dirs_exist_ok=True)
p = root / 'GGUF/Forward.hs'
s = p.read_text()
a,b = s.split('forwardSequenceExperiment mode policy probe m tokens emit = do\n',1)
body,tail = b.split('foreign import ccall "mt_fw_copy"',1)
def replace(old,new):
    global body
    if old not in body:
        if (
            old.startswith("withActivationWorkspaceMode mode ")
            and new.startswith("withActivationWorkspaceMode Int8Activation ")
            and new in body
        ):
            return
        raise RuntimeError('source mismatch: '+old)
    body=body.replace(old,new)
replace('withFloatBuffer (vocabulary s) $ \\logits -> do','withFloatBuffer (vocabulary s) $ \\logits -> timed 1 $ do')
replace('let layer name = open (','let layer name = timed 2 $ open (')
for old,new in [('embeddingLookup emb token x','timed 3 $ embeddingLookup emb token x'),('readRowInto nw 0 w','timed 4 $ readRowInto nw 0 w'),('readRowInto qn 0 w','timed 4 $ readRowInto qn 0 w'),('readRowInto kn 0 w','timed 4 $ readRowInto kn 0 w'),('readRowInto finalNorm 0 w','timed 4 $ readRowInto finalNorm 0 w'),('copy d x z','timed 5 $ copy d x z'),('rms d (epsilon s) w','timed 6 $ rms d (epsilon s) w'),('headNorm k (','timed 6 $ headNorm k ('),('if useFloat then','timed 7 $ if useFloat then'),('rotate s pos','timed 8 $ rotate s pos'),('attend s count i pos','timed 9 $ attend s count i pos'),('add d y x','timed 10 $ add d y x'),('withBufferPtr g $','timed 11 $ withBufferPtr g $'),('if policy == LastFFNOutputFloat then','timed 12 $ if policy == LastFFNOutputFloat then'),('run (\\n x -> quantizeInto n x ws)','run (\\n x -> timed 13 $ quantizeInto n x ws)'),('withActivationWorkspaceMode mode (maximum [d,f,q]) $ \\ws ->\n                run (\\_ _ -> return ())','withActivationWorkspaceMode Int8Activation (maximum [d,f,q]) $ \\ws ->\n                run (\\_ _ -> return ())')]: replace(old,new)
p.write_text(a.replace('import GGUF.Architecture','import GGUF.ForwardProfile (timed)\nimport GGUF.Architecture')+'forwardSequenceExperiment mode policy probe m tokens emit = timed 14 $ do\n'+body+'foreign import ccall "mt_fw_copy"'+tail)
app=Path('app/ValidateSequence.hs').read_text()
app=app.replace('import GGUF.Forward (','import GGUF.ForwardProfile (timed, reset, report)\nimport GGUF.Forward (',1)
app=app.replace('main = do','main = do\n    reset\n    timed 0 runMain\n    report\n\nrunMain :: IO ()\nrunMain = do',1)
(root/'ValidateSequence.hs').write_text(app)
