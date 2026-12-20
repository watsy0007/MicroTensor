#!/usr/bin/env python3
"""Compare the split and unified layer paths using existing acceptance tools."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

p = argparse.ArgumentParser()
p.add_argument('--backend', choices=['cpu', 'metal'], required=True)
a = p.parse_args()
root = Path('benches/baseline/m735') / a.backend
for mode in ('split', 'unified'):
    env = dict(os.environ, MT_FFN_PLAN='planned', MT_ATTENTION_PLAN='planned', MT_LAYER_PLAN=mode, MT_GENERATED_OPS='all')
    for script, sub in [('validate-m642.py', 'logits'), ('validate-m643.py', 'sequence')]:
        subprocess.run([sys.executable, 'tools/' + script, '--backend', a.backend,
                        '--out', str(root / mode / sub)], env=env, check=True)
for sub, pattern, expected in [('logits', '*.bin', 4), ('sequence', '*.tokens', 12)]:
    old = root / 'split' / sub
    new = root / 'unified' / sub
    names = sorted(p.name for p in old.glob(pattern))
    if len(names) != expected or names != sorted(p.name for p in new.glob(pattern)):
        raise RuntimeError('unexpected acceptance output set: ' + sub)
    for name in names:
        if (old / name).read_bytes() != (new / name).read_bytes():
            raise RuntimeError('split/unified mismatch: ' + name)
        print('M735 BITWISE PASS', sub, name, flush=True)
print('M735 LAYER PLAN PARITY: 16/16 PASS', flush=True)
