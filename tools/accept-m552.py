#!/usr/bin/env python3
import argparse
import array
import math
import os
from pathlib import Path
import subprocess
import sys

CHECKPOINTS = (1, 8, 32, 128, 256, 512, 1024)
MODELS = (('qwen', 'QWEN', 151936), ('smol', 'SMOL', 49152))


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def read_row(f, vocab):
    a = array.array('f')
    a.fromfile(f, vocab)
    if sys.byteorder != 'little':
        a.byteswap()
    require(all(map(math.isfinite, a)), 'nonfinite logits')
    return a


def verify(path, vocab):
    size = len(CHECKPOINTS) * vocab * 4
    require(path.stat().st_size == 2 * size, f'{path}: wrong output size')
    with path.open('rb') as f:
        require(f.read(size) == f.read(size), f'{path}: reset mismatch')
    print(f'{path.name}: RESET BITWISE PASS', flush=True)


def compare(cpu, metal, vocab):
    verify(cpu, vocab)
    verify(metal, vocab)
    with cpu.open('rb') as f, metal.open('rb') as g:
        for pos in CHECKPOINTS:
            x, y = read_row(f, vocab), read_row(g, vocab)
            norm = math.fsum(v*v for v in x)
            require(norm > 0, 'zero reference norm')
            rel = math.sqrt(math.fsum((a-b)**2 for a,b in zip(x,y))/norm)
            maxabs = max(abs(a-b) for a,b in zip(x,y))
            topx = sorted(range(vocab), key=lambda i: (-x[i], i))[:5]
            topy = sorted(range(vocab), key=lambda i: (-y[i], i))[:5]
            ok = rel <= 1e-4 and maxabs <= 1e-3 and topx == topy
            print(f'length={pos} relative_l2={rel:.9g} max_abs={maxabs:.9g} top5={topx == topy} {"PASS" if ok else "FAIL"}', flush=True)
            require(ok, f'accuracy failure at length {pos}')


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
