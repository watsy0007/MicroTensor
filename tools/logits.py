"""Shared binary logits validation and cross-backend comparison."""
import array
import math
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
