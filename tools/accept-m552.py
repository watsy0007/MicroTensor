#!/usr/bin/env python3
import argparse
import array
import math
import os
from pathlib import Path
import subprocess
import sys

from logits import CHECKPOINTS, MODELS, require, read_row, verify, compare

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--backend', required=True, choices=('cpu','metal','compare'))
    p.add_argument('--out', type=Path, default=Path('benches/baseline/m552'))
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    for name, var, vocab in MODELS:
        print(name, flush=True)
        if a.backend == 'compare':
            for backend in ('cpu','metal'):
                require('M552 RUNTIME: PASS' in (a.out/f'{name}-{backend}.log').read_text(), 'missing runtime PASS')
            compare(a.out/f'{name}-cpu.bin', a.out/f'{name}-metal.bin', vocab)
            continue
        exe = 'build/accept-cpu' if a.backend == 'cpu' else 'build/reference/macos/accept-metal'
        dest = a.out/f'{name}-{a.backend}.bin'
        dest.unlink(missing_ok=True)
        env = dict(os.environ, MT_VALIDATION_BIN=str(dest.resolve()))
        log = a.out/f'{name}-{a.backend}.log'
        with log.open('w') as f:
            subprocess.run([exe, os.environ[var], str(vocab)], env=env, stdout=f, stderr=subprocess.STDOUT, check=True)
        require('M552 RUNTIME: PASS' in log.read_text(), 'missing runtime PASS')
        verify(dest, vocab)
    print('M552 ACCURACY: 14/14 PASS' if a.backend == 'compare' else f'M552 {a.backend.upper()}: 2/2 PASS')


if __name__ == '__main__':
    main()
