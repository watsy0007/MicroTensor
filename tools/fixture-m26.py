import struct
from pathlib import Path
pieces = [b'<unk>', b'<s>', b'</s>'] + [f'<0x{i:02X}>'.encode() for i in range(256)] + [b' ', b'a', b'b', b' ab']
# Merge space+a first, then b: use a+b token instead and merge space+ab.
pieces.insert(262,b'ab')
# 264 entries; final token is 263.
Path('build').mkdir(exist_ok=True)
with open('build/m26-tokenizer.bin','wb') as f:
    f.write(struct.pack('<I',max(map(len,pieces))))
    for i,p in enumerate(pieces):
        f.write(struct.pack('<fI',float(i),len(p))); f.write(p)
