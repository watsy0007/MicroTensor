import random, struct
from pathlib import Path
r = random.Random(25)
for j in (1,2,4):
    m,f,l,h,v,t=8,12,2,4,7,5
    k=j*(m//h)
    dims=[v*m]+[n for size in (m,m*m,k*m,k*m,m*m,m,f*m,m*f,f*m) for n in [size]*l]+[m,t*(m//h),v*m]
    data=[r.uniform(-0.7,0.7) for n in dims for _ in range(n)]
    Path('build').mkdir(exist_ok=True)
    Path('build/m25-%d.bin'%j).write_bytes(struct.pack('<7i',m,f,l,h,j,-v,t)+struct.pack('<%df'%len(data),*data))
