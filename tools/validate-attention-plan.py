#!/usr/bin/env python3
"""Compare the legacy and persistent Attention paths using existing acceptance tools."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

p = argparse.ArgumentParser()
p.add_argument('--backend', choices=['cpu', 'metal'], required=True)
a = p.parse_args()
root = Path('benches/baseline/m734') / a.backend
for mode in ('legacy', 'planned'):
    env = dict(os.environ, MT_LAYER_PLAN="split", MT_FFN_PLAN='planned', MT_ATTENTION_PLAN=mode, MT_GENERATED_OPS='all')
    for script, sub in [('validate-m642.py', 'logits'), ('validate-m643.py', 'sequence')]:
        subprocess.run([sys.executable, 'tools/' + script, '--backend', a.backend,
                        '--out', str(root / mode / sub)], env=env, check=True)
for sub, pattern, expected in [('logits', '*.bin', 4), ('sequence', '*.tokens', 12)]:
    old = root / 'legacy' / sub
    new = root / 'planned' / sub
    names = sorted(p.name for p in old.glob(pattern))
    if len(names) != expected or names != sorted(p.name for p in new.glob(pattern)):
        raise RuntimeError('unexpected acceptance output set: ' + sub)
    for name in names:
        if (old / name).read_bytes() != (new / name).read_bytes():
            raise RuntimeError('legacy/planned mismatch: ' + name)
        print('M734 BITWISE PASS', sub, name, flush=True)
print('M734 ATTENTION PLAN PARITY: 16/16 PASS', flush=True)
