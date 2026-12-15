import argparse, json, sys
from pathlib import Path
from importlib import import_module
read = import_module('compare-benchmark').read
BASE = {8:(9.142599572317648,9.212545426946344,880115712),32:(8.994489130757596,9.066546849378978,880242688),128:(8.815105287185059,8.939995651081844,882552832)}
p=argparse.ArgumentParser(); p.add_argument('directory',type=Path); p.add_argument('--tolerance',type=float,default=.1); a=p.parse_args()
if not 0 <= a.tolerance < 1: p.error('invalid tolerance')
failed=False
for n,(d,f,r) in BASE.items():
    x=read(a.directory/f'mt-{n}.txt')
    ratios={'decode':x['decode_tok_s']/d,'prefill':x['prefill_tok_s']/f,'rss':x['peak_rss_bytes']/r}
    ok=ratios['decode']>=1-a.tolerance and ratios['prefill']>=1-a.tolerance and ratios['rss']<=1+a.tolerance
    failed |= not ok
    print(json.dumps({'prompt':n,'ratios':ratios,'pass':ok}))
sys.exit(int(failed))
