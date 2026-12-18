"""Qwen3 accuracy gate; no timing claims. Requires NumPy."""
import argparse
import csv
import json
import os
from pathlib import Path
import subprocess
import numpy as np

BACKENDS = {'float': 'halfvec', 'dual': 'dual-d4', 'int8': 'vec2-hw', 'outlier': 'outlier-o0'}
FLAGS = {'float': [], 'dual': ['--dual-int8'], 'int8': ['--int8'], 'outlier': ['--outlier-int8']}

def load(path, tokens, mode):
    values = {}
    with path.open() as f:
        for line in f:
            key, sep, val = line.strip().partition('=')
            if sep and (key in ('tokens', 'backend', 'sequence_forward') or key.endswith('_logits')):
                if key in values:
                    raise ValueError(f'{path}: duplicate {key}')
                values[key] = val
    expected = {f'{i}_logits' for i in range(len(tokens))}
    if set(values) != expected | {'tokens', 'backend', 'sequence_forward'}:
        raise ValueError(f'{path}: missing or extra output')
    if json.loads(values['tokens']) != tokens or values['backend'] != BACKENDS[mode] or values['sequence_forward'] != 'completed':
        raise ValueError(f'{path}: token/backend/completion mismatch')
    result = []
    for i in range(len(tokens)):
        x = np.asarray(json.loads(values[f'{i}_logits']), dtype=np.float64)
        if x.shape != (151936,) or not np.isfinite(x).all():
            raise ValueError(f'{path}: invalid logits at {i}')
        result.append(x)
    return result

def metrics(x, y):
    nx, ny = np.linalg.norm(x), np.linalg.norm(y)
    if nx == 0 or ny == 0:
        raise ValueError('zero logits norm')
    rel = np.linalg.norm(y-x)/nx
    cos = float(np.clip(np.dot(x,y)/(nx*ny), -1, 1))
    a, b = np.argsort(-x, kind='stable')[:100], np.argsort(-y, kind='stable')[:100]
    return dict(relative_l2=float(rel), cosine=cos, max_abs=float(np.max(np.abs(y-x))), top1=int(a[0]==b[0]), top10=len(set(a[:10]) & set(b[:10])), top100=len(set(a)&set(b)), passed=bool(rel<=.01 and cos>=.9999))

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--exe', default='./build/validate-sequence')
    p.add_argument('--fixtures', type=Path, default=Path('tests/fixtures/m4363c4b-tokens.json'))
    p.add_argument('--out', type=Path, default=Path('benches/m4363c4b'))
    p.add_argument('--extended', action='store_true')
    p.add_argument('--compare-all', action='store_true')
    args = p.parse_args()
    model = os.environ.get('QWEN')
    if not model or not Path(model).is_file():
        p.error('Set QWEN to the model file')
    fixtures = json.loads(args.fixtures.read_text())
    args.out.mkdir(parents=True, exist_ok=True)
    # Remove stale success summaries before running; raw logs are overwritten per case.
    for name in ('summary.json', 'positions.csv'):
        (args.out/name).unlink(missing_ok=True)
    rows = []
    for i in range(10 if args.extended else 7):
        group = f'A{i}'
        tokens = fixtures[group]
        if not tokens or any(type(t) is not int or not 0 <= t < 151936 for t in tokens):
            raise ValueError(f'invalid fixture {group}')
        modes = ['float','dual'] + (['int8','outlier'] if args.compare_all else [])
        for mode in modes:
            path = args.out / f'{group}-{mode}.out'
            with path.open('w') as out, path.with_suffix('.err').open('w') as err:
                subprocess.run([args.exe, model, *FLAGS[mode], '--logits-only', '--tokens', ','.join(map(str,tokens))], stdout=out, stderr=err, check=True)
            data = load(path, tokens, mode)
            if mode == 'float':
                ref = data
                continue
            for pos, (x,y) in enumerate(zip(ref,data)):
                row = dict(group=group, mode=mode, position=pos, token=tokens[pos], **metrics(x,y))
                rows.append(row)
                print(f"{group} {mode} pos={pos} rel_l2={row['relative_l2']:.8g} cosine={row['cosine']:.10f} target={'PASS' if row['passed'] else 'FAIL'}", flush=True)
    with (args.out/'positions.csv').open('w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader(); w.writerows(rows)
    summary = {}
    for mode in sorted({r['mode'] for r in rows}):
        rs = [r for r in rows if r['mode']==mode]
        summary[mode] = dict(positions=len(rs), passed=sum(r['passed'] for r in rs), worst_l2=max(rs,key=lambda r:r['relative_l2']), worst_cosine=min(rs,key=lambda r:r['cosine']), top1=sum(r['top1'] for r in rs))
    (args.out/'summary.json').write_text(json.dumps(summary, indent=2)+'\n')
    print(json.dumps(summary, indent=2))
    return int(summary['dual']['passed'] != summary['dual']['positions'])

if __name__ == '__main__':
    raise SystemExit(main())
