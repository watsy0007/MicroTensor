#!/usr/bin/env python3
import argparse, os, subprocess, math, sys
from pathlib import Path
from importlib import import_module
base = import_module('accept-m552')
p = argparse.ArgumentParser()
p.add_argument('--backend', choices=['cpu','metal'], required=True)
p.add_argument('--out', type=Path, default=Path('benches/baseline/logits'))
a = p.parse_args()
a.out.mkdir(parents=True, exist_ok=True)
exe = 'build/validate-runtime' if a.backend == 'cpu' else 'build/macos/validate-runtime'
for name, var, vocab in base.MODELS:
    files = []
    for mode in ('native','generated'):
        stem = a.out / f'{name}-{a.backend}-{mode}'
        dest = stem.with_suffix('.bin'); dest.unlink(missing_ok=True)
        args = [exe,mode] + (['dual' if name=='qwen' else 'float'] if a.backend=='cpu' else [])
        with stem.with_suffix('.log').open('w') as log:
            subprocess.run(args+[os.environ[var],str(vocab)], env=dict(os.environ,MT_VALIDATION_BIN=str(dest.resolve()),MT_METAL_PROFILE='1'),stdout=log,stderr=subprocess.STDOUT,check=True)
        base.require('M552 RUNTIME: PASS' in stem.with_suffix('.log').read_text(),'missing lifecycle PASS')
        base.verify(dest,vocab); files.append(dest)
    with files[0].open('rb') as f, files[1].open('rb') as g:
        for pos in base.CHECKPOINTS:
            x,y=base.read_row(f,vocab),base.read_row(g,vocab)
            rel=math.sqrt(math.fsum((u-v)**2 for u,v in zip(x,y))/max(1e-30,math.fsum(u*u for u in x)))
            err=max(abs(u-v) for u,v in zip(x,y))
            top=lambda z: sorted(range(vocab),key=lambda i:(-z[i],i))[:5]
            same=top(x)==top(y)
            print(name,pos,rel,err,same,flush=True)
            base.require(rel<=1e-5 and same,'generated logits mismatch')
print('LOGITS: 14/14 PASS')
