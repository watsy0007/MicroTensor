#!/usr/bin/env python3
from pathlib import Path
import struct

out = Path('build/gguf-fixtures')
out.mkdir(parents=True, exist_ok=True)
def header(t=0, m=0, v=3):
    return struct.pack('<4sIQQ', b'GGUF', v, t, m)
def write(name, data):
    (out / name).write_bytes(data)
write('empty.gguf', header())
write('counts.gguf', header(0x0123456789abcdef, 0xffffffffffffffff))
write('body.gguf', header(1, 2) + b'\xab')
write('bad-magic.gguf', b'NOPE' + header()[4:])
for v in (0, 1, 2, 4, 0xffffffff):
    write(f'version-{v}.gguf', header(v=v))
write('big-endian.gguf', struct.pack('>4sIQQ', b'GGUF', 3, 0, 0))
for n in range(24):
    write(f'truncated-{n}.gguf', header()[:n])
write('scalars.bin', struct.pack('<BHIQ', 0xab, 0xcdef, 0x89abcdef, 0xfedcba9876543210))
