#!/usr/bin/env python3
"""Run each current runtime configuration once, then check plan parity."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

# Historical FFN parity used the default (planned) attention path.
PLANS = {
    'legacy-ffn': ('legacy', 'planned', 'split'),
    'legacy-attention': ('planned', 'legacy', 'split'),
    'split': ('planned', 'planned', 'split'),
    'unified': ('planned', 'planned', 'unified'),
}
EDGES = [('FFN', 'legacy-ffn', 'split'),
         ('Attention', 'legacy-attention', 'split'),
         ('Layer', 'split', 'unified')]


def compare(root, left, right):
    count = 0
    for sub, pattern, expected in [('logits', '*.bin', 4), ('sequence', '*.tokens', 12)]:
        a, b = root / left / sub, root / right / sub
        names = sorted(p.name for p in a.glob(pattern))
        if len(names) != expected or names != sorted(p.name for p in b.glob(pattern)):
            raise RuntimeError(f'unexpected output set: {left}/{right}/{sub}')
        for name in names:
            if (a / name).read_bytes() != (b / name).read_bytes():
                raise RuntimeError(f'plan mismatch: {left}/{right}/{sub}/{name}')
            count += 1
    return count


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--backend', required=True, choices=('cpu', 'metal'))
    p.add_argument('--suite', choices=('smoke', 'full'), default='full')
    p.add_argument('--out', type=Path, default=Path('benches/validation'))
    p.add_argument('--dry-run', action='store_true')
    a = p.parse_args()
    modes = ('unified',) if a.suite == 'smoke' else tuple(PLANS)
    jobs = [('validate-sequence.py', 'sequence')] if a.suite == 'smoke' else [
        ('validate-logits.py', 'logits'), ('validate-sequence.py', 'sequence')]
    if a.dry_run:
        for mode in modes:
            print(mode, PLANS[mode], [s for s, _ in jobs])
        print('model processes:', 4 if a.suite == 'smoke' else 64)
        return
    for var in ('QWEN', 'SMOL'):
        if not os.environ.get(var) or not Path(os.environ[var]).is_file():
            p.error(f'{var} must point to a model file')
    parent = a.out / a.backend
    parent.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix=a.suite + '-', dir=parent))
    print('validation output:', root, flush=True)
    summary = {'backend': a.backend, 'suite': a.suite, 'status': 'running', 'jobs': [], 'parity': {}}
    start = time.monotonic()
    try:
        for mode in modes:
            ffn, attn, layer = PLANS[mode]
            env = dict(os.environ, MT_FFN_PLAN=ffn, MT_ATTENTION_PLAN=attn,
                       MT_LAYER_PLAN=layer, MT_GENERATED_OPS='all')
            for script, sub in jobs:
                cmd = [sys.executable, 'tools/' + script, '--backend', a.backend,
                       '--out', str(root / mode / sub)]
                if a.suite == 'smoke':
                    cmd += ['--steps', '8']
                t = time.monotonic()
                subprocess.run(cmd, env=env, check=True)
                summary['jobs'].append({'plan': mode, 'kind': sub, 'seconds': time.monotonic()-t})
        if a.suite == 'full':
            for name, left, right in EDGES:
                count = compare(root, left, right)
                summary['parity'][name] = count
                print(f'{name} PLAN PARITY: {count}/16 PASS', flush=True)
        summary['status'] = 'pass'
    except BaseException:
        summary['status'] = 'fail'
        raise
    finally:
        summary['seconds'] = time.monotonic()-start
        (root / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(f'{a.backend} {a.suite}: PASS ({summary["seconds"]:.2f}s)')


if __name__ == '__main__':
    main()
