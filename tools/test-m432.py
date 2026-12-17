"""Compare native embedding output against independent raw file decoding."""
import ast
import os
import math
import re
import struct
import subprocess
import sys


def run(path):
    report = subprocess.check_output([sys.argv[1], path], text=True)
    assert 'schema_validation=passed' in report
    m = re.search(r'^token_embd.weight shape=\[(\d+),\s*(\d+)\] type=(F32|Q8_0) offset=(\d+) bytes=(\d+)$', report, re.M)
    if not m:
        raise ValueError('missing embedding descriptor')
    d, n, kind, offset, size = m.groups()
    d, n, offset, size = map(int, (d,n,offset,size))
    stride = d*4 if kind == 'F32' else d//32*34
    assert size == stride*n
    output = subprocess.check_output([sys.argv[2], path], text=True)
    assert f'row_bytes={stride}' in output.splitlines()
    rows = []
    with open(path, 'rb') as f:
        for line in output.splitlines():
            if not line.startswith('row='):
                continue
            token, values = line[4:].split(' ',1)
            token = int(token)
            actual = ast.literal_eval(values)
            f.seek(offset+token*stride)
            raw = f.read(stride)
            assert len(raw)==stride
            if kind == 'F32':
                expected = struct.unpack(f'<{d}f',raw)
            else:
                expected = []
                for j in range(0,stride,34):
                    scale, *q = struct.unpack('<e32b',raw[j:j+34])
                    expected.extend(scale*x for x in q)
            assert len(actual)==d
            assert all(math.isfinite(a) and math.isfinite(b) and math.isclose(a,b,rel_tol=2e-6,abs_tol=1e-8) for a,b in zip(actual,expected)), (kind,token)
            rows.append(token)
            print(f'{kind} token={token} max_abs={max(abs(a-b) for a,b in zip(actual,expected)):.9g} passed')
    assert rows == [0,n//2,n-1,0]
    print('embedding_validation=passed')


if __name__ == '__main__':
    for key in ('SMOL','QWEN'):
        run(os.environ[key])
