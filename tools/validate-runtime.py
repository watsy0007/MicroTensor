#!/usr/bin/env python3
"""Run each current runtime configuration once, then check plan parity."""
import argparse
import hashlib
import platform
import shutil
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


def version(*args):
    try:
        return subprocess.check_output(args, stderr=subprocess.DEVNULL, text=True).strip()
    except (OSError, subprocess.CalledProcessError):
        return None


def metadata(backend, full):
    build = Path('build/macos' if backend == 'metal' else 'build')
    def identity(path):
        if not full:
            return dict(name=path.name, bytes=path.stat().st_size)
        with path.open('rb') as f:
            digest = hashlib.sha256()
            for block in iter(lambda: f.read(1024 * 1024), b''):
                digest.update(block)
        return dict(name=path.name, bytes=path.stat().st_size, sha256=digest.hexdigest())
    return dict(commit=version('git', 'rev-parse', 'HEAD'),
                tracked_changes=version('git', 'status', '--porcelain', '-uno'),
                platform=platform.platform(), python=sys.version.split()[0],
                mhs=version('mhs', '--version'), cc=version('cc', '--version'),
                binaries=[identity(build / exe) for exe in ('generate-gguf','validate-runtime')],
                models={key: identity(Path(os.environ[key])) for key in ('QWEN','SMOL')})


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--backend', required=True, choices=('cpu', 'metal'))
    p.add_argument('--suite', choices=('smoke', 'full'), default='full')
    p.add_argument('--out', type=Path, default=Path('benches/validation'))
    p.add_argument('--dry-run', action='store_true')
    p.add_argument('--keep-outputs', action='store_true', help='retain raw parity files after success')
    a = p.parse_args()
    modes = ('unified',) if a.suite == 'smoke' else tuple(PLANS)
    jobs = [('validate-sequence.py', 'sequence')] if a.suite == 'smoke' else [
        ('validate-logits.py', 'logits'), ('validate-sequence.py', 'sequence')]
    schedule = 'validate-layer-prefill.py' if a.backend == 'cpu' else 'validate-metal-chunk.py'
    if a.dry_run:
        for mode in modes:
            print(mode, PLANS[mode], [s for s, _ in jobs])
        if a.suite == 'full':
            print('unified', schedule, '(12 model processes)')
        print('model processes:', 4 if a.suite == 'smoke' else 76)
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
        summary['run'] = metadata(a.backend, a.suite == 'full')
        base = os.environ.copy()
        for key in ('MT_VALIDATE_SELECTIVE','MT_VALIDATE_LAYER_BATCH','MT_CPU_PREFILL','MT_METAL_PREFILL'):
            base.pop(key, None)
        # Compare the requested plans. Batched FFN has its own attention path
        # and its own dedicated validation, independent of these four modes.
        base.update(MT_CPU_FFN_BATCH='off', MT_METAL_FFN_BATCH='0')
        for mode in modes:
            ffn, attn, layer = PLANS[mode]
            env = dict(base, MT_FFN_PLAN=ffn, MT_ATTENTION_PLAN=attn,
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
            ffn, attn, layer = PLANS['unified']
            env = dict(base, MT_FFN_PLAN=ffn, MT_ATTENTION_PLAN=attn, MT_LAYER_PLAN=layer)
            t = time.monotonic()
            with (root / 'prefill.log').open('w') as log:
                subprocess.run([sys.executable, 'tools/' + schedule], env=env,
                               stdout=log, stderr=subprocess.STDOUT, check=True)
            summary['jobs'].append(dict(plan='unified', kind=schedule, seconds=time.monotonic()-t))
            print(schedule, 'PASS', flush=True)
        with (root / 'benchmark.log').open('wb') as out:
            for log in sorted(root.rglob('*.log')):
                if log == root / 'benchmark.log':
                    continue
                out.write(f'\n=== {log.relative_to(root)} ===\n'.encode())
                with log.open('rb') as src:
                    shutil.copyfileobj(src, out)
        if not a.keep_outputs:
            for mode in modes:
                shutil.rmtree(root / mode)
            (root / 'prefill.log').unlink(missing_ok=True)
        summary['status'] = 'pass'
    except BaseException as exc:
        summary['error'] = str(exc)
        summary['status'] = 'fail'
        raise
    finally:
        summary['seconds'] = time.monotonic()-start
        (root / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
    print(f'{a.backend} {a.suite}: PASS ({summary["seconds"]:.2f}s)')


if __name__ == '__main__':
    main()
