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

def string(b):
    return struct.pack('<Q', len(b)) + b

def entry(key, t, payload):
    return string(key.encode()) + struct.pack('<I', t) + payload

values = [(0,'B',255),(1,'b',-128),(2,'H',65535),(3,'h',-32768),
          (4,'I',4294967295),(5,'i',-2147483648),(6,'f',1.5),
          (7,'B',1),(10,'Q',2**64-1),(11,'q',-2**63),(12,'d',-2.25)]
entries = [entry('type'+str(t),t,struct.pack('<'+fmt,v)) for t,fmt,v in values]
entries += [entry('text',8,string('中文😀'.encode())),
            entry('array',9,struct.pack('<IQiii',5,3,1,-2,3)),
            entry('strings',9,struct.pack('<IQ',8,2)+string(b'a')+string(b'bc'))]
body = b''.join(entries)
write('metadata.gguf',header(0,len(entries))+body+b'END')
for name,t,payload in [('bad-type',99,b''),('bad-bool',7,b'\x02'),('bad-utf8',8,string(b'\xc0\x80')),('bad-length',8,struct.pack('<Q',2**64-1)),('bad-array',9,struct.pack('<IQ',5,2**64-1)),('nested-array',9,struct.pack('<IQ',9,0))]:
    write(name+'.gguf',header(0,1)+entry('key',t,payload))
for i in range(len(body)):
    write('meta-truncated-'+str(i)+'.gguf',header(0,len(entries))+body[:i])
write('metadata-length.txt',str(len(body)).encode())

# Reader window boundary and short final window.
from pathlib import Path
Path('build/gguf-fixtures/reader-window.bin').write_bytes(bytes(i % 251 for i in range(131081)))

# Native scanner: prefix crossing, payload crossing, oversized string, empty strings.
for name, strings in [('native-prefix', [b'x'*65525,b'',b'a']),
                      ('native-payload', [b'x'*65530,b'b']),
                      ('native-large', [b'x'*200000,b'',b'z']),
                      ('native-many', [b'']*20000), ('native-empty', [])]:
    write(name+'.bin', b''.join(map(string,strings))+b'END')
write('native-bad-length.bin',struct.pack('<Q',2**64-1)+b'END')
write('native-short.bin',struct.pack('<Q',100)+b'END')
write('native-short-prefix.bin',b'1234567')

# Tensor descriptors only; payload validation belongs to M4.1.4.
def tensor(name, dims, ty, offset=0):
    return string(name) + struct.pack('<I', len(dims)) + b''.join(struct.pack('<Q', d) for d in dims) + struct.pack('<IQ', ty, offset)
tensors = [tensor(b'weight', [32, 3], 8), tensor(b'k', [256, 2], 12, 128), tensor(b'norm', [3], 0, 416), tensor(b'future', [1], 999, 448)]
tbody = b''.join(tensors)
write('tensors.gguf', header(4) + tbody + b'END')
for i in range(len(tbody)):
    write(f'tensor-truncated-{i}.gguf', header(4) + tbody[:i])
write('tensor-length.txt', str(len(tbody)).encode())
for name, desc in [('rank', tensor(b'x', [1]*5, 0)), ('zero-rank', tensor(b'x', [], 0)), ('zero-dim', tensor(b'x', [0], 0)), ('bad-row', tensor(b'x', [16,2], 8)), ('empty-name', tensor(b'', [1], 0)), ('long-name', tensor(b'x'*65, [1], 0)), ('utf8', tensor(b'\xc0\x80', [1], 0)), ('nul', tensor(b'x\0', [1], 0))]:
    write('tensor-bad-'+name+'.gguf', header(1)+desc)

# Full layout fixtures: payload bytes are intentionally opaque.
def layout_fixture(name, descs, payload_size, meta=(), align=32):
    prefix = header(len(descs), len(meta)) + b''.join(meta) + b''.join(descs)
    write('layout-'+name+'.gguf', prefix + bytes((-len(prefix)) % align) + bytes(payload_size))
a = tensor(b'a', [32], 8, 0)
b = tensor(b'b', [4], 0, 64)
layout_fixture('valid', [b,a], 80)
layout_fixture('custom', [a,b], 80, [entry('general.alignment',4,struct.pack('<I',64))],64)
layout_fixture('overlap', [a,tensor(b'b',[4],0,32)],80)
layout_fixture('duplicate', [a,tensor(b'a',[4],0,64)],80)
layout_fixture('unaligned', [a,tensor(b'b',[4],0,35)],80)
layout_fixture('short', [a,b],79)
layout_fixture('unknown', [tensor(b'x',[1],999)],32)
layout_fixture('huge-offset', [tensor(b'x',[1],0,2**64-32)],32)
layout_fixture('bad-align', [a],64,[entry('general.alignment',4,struct.pack('<I',0))])
layout_fixture('bad-type', [a],64,[entry('general.alignment',10,struct.pack('<Q',32))])
layout_fixture('duplicate-align', [a],64,[entry('general.alignment',4,struct.pack('<I',32))]*2)
layout_fixture('trailing', [a,b],96)

layout_fixture('model', [b,a], 80, [entry('general.architecture',8,string(b'test')),entry('tokens',9,struct.pack('<IQ',8,2)+string(b'a')+string(b'bc'))])
layout_fixture('model-duplicate', [a,b],80,[entry('key',4,struct.pack('<I',1))]*2)

# M4.2.1: two rows, two blocks per row, different scales.
qdesc = tensor(b'q8', [64, 2], 8)
qprefix = header(1) + qdesc
qpayload = b''.join(struct.pack('<e32b', scale, *range(-16, 16)) for scale in (0.5, -2.0, 0.0, 4.0))
write('q8-rows.gguf', qprefix + bytes((-len(qprefix)) % 32) + qpayload)

# M4.2.3: mixed storage, matching logical dimensions, nonzero F32 values.
prefix = header(3) + tensor(b'q8', [64,2], 8) + tensor(b'f32', [64,2], 0, 160) + tensor(b'f16', [64,2], 1, 672)
write('mixed-rows.gguf', prefix + bytes((-len(prefix)) % 32) + qpayload + bytes(24) + struct.pack('<128f', *[i-64 for i in range(128)]) + bytes(256))
