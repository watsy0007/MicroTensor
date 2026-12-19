#!/usr/bin/env python3
"""Reuse M552 acceptance; verify every same-process Metal session release."""
import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
RELEASE = re.compile(r'^metal_release live_bytes=(\d+) peak_bytes=(\d+) live_buffers=(\d+) device_bytes=(\d+)$', re.M)

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def run(backend, out, env):
    subprocess.run([sys.executable, 'tools/accept-m552.py', '--backend', backend, '--out', str(out)], cwd=ROOT, env=env, check=True)

def verify(log, mode):
    s = log.read_text()
    rows = [tuple(map(int, m)) for m in RELEASE.findall(s)]
    modes = re.findall(r'^metal_weights=(\w+)$', s, re.M)
    require(len(rows) == 11, f'{log}: expected 11 releases, got {len(rows)}')
    require(modes == [mode]*11, f'{log}: unexpected loading modes {modes}')
    require(all(live == 0 and count == 0 for live, _, count, _ in rows), f'{log}: live resources')
    device = [r[3] for r in rows]
    # Conservative acceptance budget, not a proof of physical memory reclamation.
    require(max(device) <= 8*1024*1024, f'{log}: device residual exceeds 8 MiB: {device}')
    require(max(device[3:])-min(device[3:]) <= 1024*1024, f'{log}: repeated-session device spread exceeds 1 MiB: {device}')
    print(f'{log.name} {mode}: 11/11 RELEASE PASS device_bytes={device}', flush=True)

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--backend', required=True, choices=('cpu','metal'))
    p.add_argument('--out', type=Path, default=Path('benches/baseline/m554'))
    a = p.parse_args()
    out = a.out.resolve()
    env = dict(os.environ)
    if a.backend == 'cpu':
        run('cpu', out/'cpu', env)
        return
    for mode in ('mapped','copy'):
        dest = out/mode
        dest.mkdir(parents=True, exist_ok=True)
        for name in ('qwen','smol'):
            for ext in ('bin','log'):
                f = f'{name}-cpu.{ext}'
                shutil.copyfile(out/'cpu'/f, dest/f)
        e = dict(env, MT_METAL_PROFILE='1', MT_METAL_WEIGHTS=mode)
        run('metal', dest, e)
        run('compare', dest, e)
        for name in ('qwen','smol'):
            verify(dest/f'{name}-metal.log', mode)
    print('M554 FINAL ACCEPTANCE: 28/28 ACCURACY, 44/44 RELEASE PASS')

if __name__ == '__main__':
    main()
