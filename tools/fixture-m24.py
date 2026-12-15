import struct
from pathlib import Path
# One layer, dim=2, vocab=3, zero branches; tied and untied classifier.
for tied in (True,False):
    h=[2,2,1,1,1,3 if tied else -3,4]
    e=[1,2,3,4,-1,2]
    data=e+[1,1]+[0]*16+[1,1]+[0]*12+[1,1]+[99]*8
    if not tied: data += [1,0,0,1,1,1]
    Path('build').mkdir(exist_ok=True)
    Path('build/m24-'+('tied' if tied else 'untied')+'.bin').write_bytes(struct.pack('<7i',*h)+struct.pack('<%df'%len(data),*data))
