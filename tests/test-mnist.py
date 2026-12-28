"""Offline IDX and native minibatch contract checks."""
import ctypes as c
from pathlib import Path
import os
import shlex
import struct
import subprocess
import tempfile


def test(root):
    lib = root / "mnist.so"
    subprocess.run([*shlex.split(os.getenv("CC", "cc")), "-std=c11", "-shared",
                    "-fPIC", "native/mnist.c", "-o", str(lib)], check=True)
    api = c.CDLL(str(lib))
    ptr, i64, floats = c.c_void_p, c.c_int64, c.POINTER(c.c_float)
    api.mt_mnist_open.argtypes = [c.c_char_p, c.c_char_p, i64]
    api.mt_mnist_open.restype = ptr
    api.mt_mnist_close.argtypes = [ptr]
    api.mt_mnist_close.restype = None
    api.mt_mnist_order.argtypes = [ptr, i64]
    api.mt_mnist_order.restype = None
    api.mt_mnist_batch.argtypes = [ptr, i64, i64, floats, floats]
    api.mt_mnist_batch.restype = i64
    x, y = root / "x", root / "y"
    images = struct.pack(">4I", 2051, 10, 28, 28) + b"".join(
        bytes([i, 255]) + bytes(782) for i in range(10))
    labels = struct.pack(">2I", 2049, 10) + bytes(range(10))

    def load(a, b):
        x.write_bytes(a)
        y.write_bytes(b)
        return api.mt_mnist_open(bytes(x), bytes(y), 10)

    for bad in (images[1:], images[:-1], images + b"!", bytes(4) + images[4:],
                images[:8] + struct.pack(">2I", 14, 56) + images[16:]):
        assert not load(bad, labels)
    for bad in (labels[:-1], labels + b"!", labels[:-1] + bytes([10]),
                struct.pack(">2I", 2049, 9) + labels[8:]):
        assert not load(images, bad)
    d = load(images, labels)
    assert d
    a, b = (c.c_float * 7840)(), (c.c_float * 100)()
    try:
        for start, count in [(-1, 1), (0, 0), (0, 11), (9, 2), (2**63-1, 1)]:
            assert not api.mt_mnist_batch(d, start, count, a, b)

        def rows(seed):
            api.mt_mnist_order(d, seed)
            assert api.mt_mnist_batch(d, 0, 10, a, b)
            order = []
            for i in range(10):
                target = b[10*i:10*i+10]
                k = target.index(1)
                assert sum(target) == 1
                assert abs(a[784*i] - k/255) < 1e-7 and a[784*i+1] == 1
                order.append(k)
            return order

        shuffled = rows(12346)
        assert shuffled == rows(12346) and shuffled != rows(12347)
        assert sorted(shuffled) == rows(0) == list(range(10))
        assert api.mt_mnist_batch(d, 9, 1, a, b) and b[9] == 1
    finally:
        api.mt_mnist_close(d)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        test(Path(directory))
    print("MNIST IDX + native batches PASS")
