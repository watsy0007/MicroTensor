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
