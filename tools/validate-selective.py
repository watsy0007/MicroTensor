#!/usr/bin/env python3
"""Compare selected logits and subsequent decode against all-logits execution."""
import argparse
import os
import subprocess
import tempfile
from pathlib import Path
from logits import MODELS

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--backend', choices=['cpu', 'metal'], required=True)
a = p.parse_args()
exe = 'build/validate-runtime' if a.backend == 'cpu' else 'build/macos/validate-runtime'
with tempfile.TemporaryDirectory() as tmp:
    for name, var, vocab in MODELS:
        for mode in ('native', 'generated'):
            dest = Path(tmp) / f'{name}-{mode}.bin'
            args = [exe, mode] + (['dual' if name == 'qwen' else 'float'] if a.backend == 'cpu' else [])
            subprocess.run(args + [os.environ[var], str(vocab)], check=True,
                           env=dict(os.environ, MT_VALIDATE_SELECTIVE='1', MT_VALIDATION_BIN=str(dest), MT_GENERATED_OPS='all'))
            data = dest.read_bytes()
            size = vocab * 4
            if len(data) != 20 * size:
                raise RuntimeError('unexpected logits count')
            rows = [data[i:i+size] for i in range(0, len(data), size)]
            if rows[17:] != [rows[i] for i in (7, 15, 16)]:
                raise RuntimeError(f'{name}/{mode}: selective logits mismatch')
            print(f'{name}/{mode}: 3/3 BITWISE PASS', flush=True)
print('SELECTIVE LOGITS: 12/12 BITWISE PASS')
