import csv
import argparse
import hashlib
import json
import os
import subprocess
import time

from pathlib import Path
from functools import lru_cache

import numpy as np


parser = argparse.ArgumentParser()
parser.add_argument('--baseline', type=Path, default=Path('benches/m451/baseline/validate-sequence'))
parser.add_argument('--suite', choices=['all', 'runtime', 'accuracy', 'lifecycle'], default='all')
parser.add_argument('--compare-all', action='store_true')
parser.add_argument('--basic', action='store_true')
parser.add_argument('--refresh-reference', action='store_true')
parser.add_argument('--reference-only', action='store_true')
args = parser.parse_args()

base = args.baseline.resolve()

if not base.is_file() or not os.access(base, os.X_OK):
    parser.error('Historical baseline executable missing or not executable')

if args.reference_only or args.suite in ('all', 'runtime'):
    if not base.is_file() or not os.access(base, os.X_OK):
        parser.error(
            'Historical baseline executable missing or not executable'
        )

root = Path('benches/runtime/prefill')
root.mkdir(parents=True, exist_ok=True)

cache = Path('benches/runtime/reference')
cache.mkdir(parents=True, exist_ok=True)

summary = root / 'summary.json'

if not args.reference_only:
    summary.unlink(missing_ok=True)

exe = Path('build/validate-prefill').resolve()
session = Path('build/validate-session').resolve()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


@lru_cache(maxsize=None)
def sha256_file(path):
    h = hashlib.sha256()

    with Path(path).open('rb') as f:
        while chunk := f.read(4 * 1024 * 1024):
            h.update(chunk)

    return h.hexdigest()

def validate_environment():
    if args.reference_only or args.suite in (
        'all', 'runtime', 'lifecycle'
    ):
        models = ('QWEN', 'SMOL')
    else:
        models = ('QWEN',)

    for name in models:
        path = os.environ.get(name)

        require(
            bool(path) and Path(path).is_file(),
            f'Set {name} to a valid GGUF model'
        )

    if args.reference_only or args.suite in ('all', 'runtime'):
        require(
            base.is_file() and os.access(base, os.X_OK),
            f'Missing or non-executable baseline: {base}'
        )

def parse_output(path, marker, vocab, binary=None):
    backend = []
    keys = []
    arrays = []
    completed = False

    with path.open() as f:
        for line in f:
            line = line.rstrip('\n')

            if line == marker:
                completed = True

            if line.startswith('backend='):
                backend.append(line)

            k, sep, v = line.partition('=')

            if not sep:
                continue

            if binary is None and k.endswith('_logits'):
                a = np.asarray(json.loads(v), dtype=np.float32)

                require(
                    a.shape == (vocab,),
                    f'invalid logits shape: {k}'
                )

                require(np.isfinite(a).all(), f'nonfinite: {k}')

                keys.append(k)
                arrays.append(a)

            elif binary is not None and k.endswith('_logits_binary'):
                require(int(v) == vocab, f'invalid count: {k}')
                keys.append(k.removesuffix('_binary'))

    require(completed, f'missing marker: {path}')
    require(len(backend) == 1, f'invalid backend: {path}')

    if binary is not None:
        expected = len(keys) * vocab * 4

        require(
            binary.stat().st_size == expected,
            f'invalid binary size: {binary}'
        )

        data = np.fromfile(binary, dtype=np.float32)
        data = data.reshape(len(keys), vocab)

        require(np.isfinite(data).all(), f'nonfinite: {binary}')

        arrays = list(data)

    return backend, list(zip(keys, arrays))


def run(cmd, name, marker, vocab, binary=False):
    out = root / (name + '.out')
    err = root / (name + '.err')
    raw = root / (name + '.bin')

    env = os.environ.copy()
    env.pop('MT_VALIDATION_BIN', None)

    if binary:
        raw.unlink(missing_ok=True)
        env['MT_VALIDATION_BIN'] = str(raw.resolve())

    t0 = time.perf_counter()

    with out.open('w') as stdout, err.open('w') as stderr:
        subprocess.run(
            cmd,
            stdout=stdout,
            stderr=stderr,
            env=env,
            check=True
        )

    t1 = time.perf_counter()

    result = parse_output(
        out, marker, vocab,
        raw if binary else None
    )

    t2 = time.perf_counter()

    print(
        f'{name}: exec={t1-t0:.3f}s '
        f'parse={t2-t1:.3f}s',
        flush=True
    )

    return result


def reference(path, mode, vocab, ts, name):
    identity = dict(
        version=1,
        baseline=sha256_file(str(base)),
        model=sha256_file(str(Path(path).resolve())),
        mode=mode,
        vocab=vocab,
        tokens=ts
    )

    digest = hashlib.sha256(
        json.dumps(identity, sort_keys=True).encode()
    ).hexdigest()

    meta = cache / (digest + '.json')
    data = cache / (digest + '.npy')

    if (
        not args.refresh_reference
        and meta.is_file()
        and data.is_file()
    ):
        info = json.loads(meta.read_text())

        require(info['identity'] == identity, 'cache identity mismatch')
        require(len(info['backend']) == 1, 'invalid cached backend')
        require(len(info['keys']) == len(ts), 'invalid cached keys')
        require(
            info['data_sha256'] == sha256_file(str(data)),
            'reference cache checksum mismatch'
        )

        a = np.load(data, allow_pickle=False)

        require(a.dtype == np.float32, 'invalid cache dtype')
        require(a.shape == (len(ts), vocab), 'invalid cache shape')
        require(np.isfinite(a).all(), 'nonfinite reference')

        print(f'{name}: reference cache HIT', flush=True)

        return info['backend'], list(zip(info['keys'], a))

    flags = ['--dual-int8'] if mode == 'dual' else []

    backend, ref = run(
        [
            str(base), path, *flags,
            '--logits-only',
            '--tokens', ','.join(map(str, ts))
        ],
        name,
        'sequence_forward=completed',
        vocab
    )

    require(len(ref) == len(ts), 'invalid reference length')

    data_tmp = data.with_suffix('.tmp.npy')
    meta_tmp = meta.with_suffix('.tmp.json')

    np.save(data_tmp, np.stack([a for _, a in ref]))

    info = dict(
        identity=identity,
        backend=backend,
        keys=[k for k, _ in ref],
        data_sha256=sha256_file(str(data_tmp))
    )

    meta_tmp.write_text(json.dumps(info, indent=2) + '\n')

    data_tmp.replace(data)
    meta_tmp.replace(meta)

    return backend, ref


def equal(got, ref):
    k, a = got
    rk, r = ref

    return (
        k == rk
        and a.shape == r.shape
        and np.array_equal(
            a.view(np.uint32),
            r.view(np.uint32)
        )
    )

def validate_runtime():
    rows = []
    session_positions = 0
    session_passed = 0
    for model, mode, vocab in [
        ('QWEN', 'float', 151936),
        ('QWEN', 'dual', 151936),
        ('SMOL', 'float', 49152)
    ]:
        name = model.lower() + '-' + mode
        path = os.environ[model]

        b0, ref0 = reference(
            path, mode, vocab,
            [0, 1, 17],
            name + '-session-ref'
        )

        require(len(ref0) == 3, 'invalid session reference')

        if not args.reference_only:
            for cap0 in [3, 32]:
                c0, got0 = run(
                    [str(session), path, mode, str(cap0), '0,1,17'],
                    name + '-session-' + str(cap0),
                    'session=completed',
                    vocab,
                    binary=True
                )

                require(c0 == b0, 'session backend mismatch')
                require(len(got0) == 6, 'invalid session output length')

                checks = [
                    equal(g, r)
                    for g, r in zip(got0, ref0 * 2)
                ]

                session_positions += len(checks)
                session_passed += sum(checks)

                require(all(checks), 'session bitwise mismatch')

        b, short = reference(
            path, mode, vocab,
            [42, 17, 0],
            name + '-short-ref'
        )

        for n, cap in [(8, 8), (32, 128), (128, 512)]:
            ts = [(i * 7919 + 17) % vocab for i in range(n)]

            rb, ref = reference(
                path, mode, vocab, ts,
                name + '-' + str(n) + '-ref'
            )

            require(rb == b, 'reference backend mismatch')
            require(len(ref) == n, 'invalid reference length')
            require(len(short) == 3, 'invalid short reference')

            if args.reference_only:
                continue

            c, got = run(
                [
                    str(exe), path, mode, str(cap),
                    ','.join(map(str, ts))
                ],
                name + '-' + str(cap),
                'prefill=completed',
                vocab,
                binary=True
            )

            expected = ref + short + ref

            require(b == c, 'prefill backend mismatch')
            require(len(got) == len(expected), 'invalid prefill length')

            start = len(rows)

            for i, (g, r) in enumerate(zip(got, expected)):
                rows.append(dict(
                    model=model,
                    mode=mode,
                    capacity=cap,
                    length=n,
                    index=i,
                    passed=bool(equal(g, r))
                ))

            print(
                name,
                'length=', n,
                'capacity=', cap,
                'passed=', sum(x['passed'] for x in rows[start:]),
                '/', len(expected),
                flush=True
            )


    if args.reference_only:
        print('REFERENCE CACHE: READY')
    else:
        result = dict(
            session_positions=session_positions,
            session_passed=session_passed,
            positions=len(rows),
            passed=sum(x['passed'] for x in rows),
            results=rows
        )

        summary.write_text(json.dumps(result, indent=2) + '\n')

        print('SESSION:', session_passed, '/', session_positions)
        print('PREFILL:', result['passed'], '/', result['positions'])

        require(session_positions == session_passed == 36,
                'session validation failed')

        require(result['positions'] == result['passed'] == 1035,
                'prefill validation failed')


# ============================================================
# Accuracy validation
# ============================================================

BACKENDS = {
    'float': 'halfvec',
    'dual': 'dual-d4',
    'int8': 'vec2-hw',
    'outlier': 'outlier-o0'
}

FLAGS = {
    'float': [],
    'dual': ['--dual-int8'],
    'int8': ['--int8'],
    'outlier': ['--outlier-int8']
}

QWEN_VOCAB = 151936

ACCURACY_FIXTURES = Path(
    'tests/fixtures/accuracy-tokens.json'
)

ACCURACY_ROOT = Path('benches/runtime/accuracy')


def accuracy_metrics(x, y):
    # Preserve float64 metric accumulation.
    x = np.asarray(x, dtype=np.float64)
    y = np.asarray(y, dtype=np.float64)

    nx = np.linalg.norm(x)
    ny = np.linalg.norm(y)

    require(nx > 0 and ny > 0, 'zero logits norm')

    rel = np.linalg.norm(y - x) / nx

    cos = float(np.clip(
        np.dot(x, y) / (nx * ny),
        -1,
        1
    ))

    a = np.argsort(-x, kind='stable')[:100]
    b = np.argsort(-y, kind='stable')[:100]

    return dict(
        relative_l2=float(rel),
        cosine=cos,
        max_abs=float(np.max(np.abs(y - x))),
        top1=int(a[0] == b[0]),
        top10=len(set(a[:10]) & set(b[:10])),
        top100=len(set(a) & set(b)),
        passed=bool(rel <= .01 and cos >= .9999)
    )


def accuracy_sequence(model, group, mode, tokens):
    exe = Path('build/validate-sequence').resolve()

    name = f'{group}-{mode}'

    out = ACCURACY_ROOT / (name + '.out')
    err = ACCURACY_ROOT / (name + '.err')
    raw = ACCURACY_ROOT / (name + '.bin')

    raw.unlink(missing_ok=True)

    env = os.environ.copy()
    env['MT_VALIDATION_BIN'] = str(raw.resolve())

    t0 = time.perf_counter()

    with out.open('w') as stdout, err.open('w') as stderr:
        subprocess.run(
            [
                str(exe),
                model,
                *FLAGS[mode],
                '--logits-binary',
                '--tokens',
                ','.join(map(str, tokens))
            ],
            stdout=stdout,
            stderr=stderr,
            env=env,
            check=True
        )

    t1 = time.perf_counter()

    backend, result = parse_output(
        out,
        'sequence_forward=completed',
        QWEN_VOCAB,
        raw
    )

    require(
        backend == ['backend=' + BACKENDS[mode]],
        f'{name}: backend mismatch: {backend}'
    )

    expected_keys = [
        f'{i}_logits'
        for i in range(len(tokens))
    ]

    require(
        [k for k, _ in result] == expected_keys,
        f'{name}: logits key mismatch'
    )

    metadata = {}

    with out.open() as f:
        for line in f:
            key, sep, value = line.strip().partition('=')

            if sep and key in (
                'tokens',
                'backend',
                'sequence_forward'
            ):
                require(
                    key not in metadata,
                    f'{name}: duplicate {key}'
                )
                metadata[key] = value

    require(
        set(metadata) == {
            'tokens',
            'backend',
            'sequence_forward'
        },
        f'{name}: invalid metadata'
    )

    require(
        json.loads(metadata['tokens']) == tokens,
        f'{name}: token mismatch'
    )

    require(
        metadata['sequence_forward'] == 'completed',
        f'{name}: incomplete sequence'
    )

    t2 = time.perf_counter()

    print(
        f'{name}: exec={t1-t0:.3f}s '
        f'parse={t2-t1:.3f}s',
        flush=True
    )

    return [a for _, a in result]


def validate_accuracy():
    model = os.environ.get('QWEN')

    require(
        model and Path(model).is_file(),
        'Set QWEN to the model file'
    )

    fixtures = json.loads(
        ACCURACY_FIXTURES.read_text()
    )

    ACCURACY_ROOT.mkdir(
        parents=True,
        exist_ok=True
    )

    for name in ('summary.json', 'positions.csv'):
        (ACCURACY_ROOT / name).unlink(missing_ok=True)

    modes = ['float', 'dual']

    if args.compare_all:
        modes += ['int8', 'outlier']

    rows = []
    expected_positions = 0

    for i in range(7 if args.basic else 10):
        group = f'A{i}'
        tokens = fixtures[group]

        require(
            bool(tokens) and all(
                type(t) is int and 0 <= t < QWEN_VOCAB
                for t in tokens
            ),
            f'invalid fixture {group}'
        )

        expected_positions += len(tokens)

        ref = accuracy_sequence(
            model, group, 'float', tokens
        )

        for mode in modes[1:]:
            got = accuracy_sequence(
                model, group, mode, tokens
            )

            require(
                len(ref) == len(got) == len(tokens),
                f'{group}-{mode}: length mismatch'
            )

            for pos, (x, y) in enumerate(zip(ref, got)):
                row = dict(
                    group=group,
                    mode=mode,
                    position=pos,
                    token=tokens[pos],
                    **accuracy_metrics(x, y)
                )

                rows.append(row)

                target = 'PASS' if row['passed'] else 'FAIL'

                print(
                    f"{group} {mode} pos={pos} "
                    f"rel_l2={row['relative_l2']:.8g} "
                    f"cosine={row['cosine']:.10f} "
                    f"target={target}",
                    flush=True
                )

    require(bool(rows), 'empty accuracy result')

    with (ACCURACY_ROOT / 'positions.csv').open(
        'w', newline=''
    ) as f:
        writer = csv.DictWriter(
            f,
            fieldnames=list(rows[0])
        )
        writer.writeheader()
        writer.writerows(rows)

    summary = {}

    for mode in modes[1:]:
        rs = [r for r in rows if r['mode'] == mode]

        require(
            len(rs) == expected_positions,
            f'{mode}: incomplete accuracy coverage'
        )

        summary[mode] = dict(
            positions=len(rs),
            passed=sum(r['passed'] for r in rs),
            worst_l2=max(
                rs,
                key=lambda r: r['relative_l2']
            ),
            worst_cosine=min(
                rs,
                key=lambda r: r['cosine']
            ),
            top1=sum(r['top1'] for r in rs)
        )

    (ACCURACY_ROOT / 'summary.json').write_text(
        json.dumps(summary, indent=2) + '\n'
    )

    print(json.dumps(summary, indent=2))

    dual = summary['dual']

    print(
        'ACCURACY:',
        dual['passed'],
        '/',
        dual['positions'],
        flush=True
    )

    require(
        dual['passed'] == dual['positions'],
        'dual accuracy validation failed'
    )

# ============================================================
# Lifecycle validation
# ============================================================

def validate_lifecycle():
    exe = Path('build/validate-lifecycle').resolve()

    cases = [
        ('QWEN', 'float'),
        ('QWEN', 'dual'),
        ('SMOL', 'float')
    ]

    passed = 0

    for model, mode in cases:
        path = os.environ[model]

        print(
            f'LIFECYCLE: {model} {mode}',
            flush=True
        )

        subprocess.run(
            [str(exe), path, mode],
            check=True
        )

        passed += 1

    print(
        'LIFECYCLE:',
        passed,
        '/',
        len(cases),
        flush=True
    )

def main():
    validate_environment()

    t0 = time.perf_counter()

    if args.reference_only:
        validate_runtime()
        return

    if args.suite in ('all', 'runtime'):
        validate_runtime()

    if args.suite in ('all', 'accuracy'):
        validate_accuracy()

    if args.suite in ('all', 'lifecycle'):
        validate_lifecycle()

    print(
        f'VALIDATION: PASS '
        f'elapsed={time.perf_counter()-t0:.3f}s',
        flush=True
    )


if __name__ == '__main__':
    main()
