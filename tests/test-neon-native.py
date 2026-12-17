import ctypes as C
import math, random, struct, sys, platform
lib=C.CDLL(sys.argv[1]); backend=lib.mt_matvec_backend()
if platform.machine().lower() in ('aarch64','arm64'):
    assert backend == 1, 'ARM64 NEON dispatch not enabled'
print('backend:', 'NEON' if backend else 'scalar fallback')
rng=random.Random(425); P=C.POINTER(C.c_float)
for kind in ('q8','f32'):
    funcs=[getattr(lib,'mt_'+kind+'_matvec'+suffix) for suffix in ('','_scalar')]
    for f in funcs:
        f.argtypes=[C.c_void_p,C.c_int64,P,C.c_int64,P,C.c_int64]; f.restype=C.c_int
    for width in ((32,64,576,1024,4096) if kind=='q8' else (1,3,7,8,9,31,32,33,576,1024,4096)):
        rows=3; x=(C.c_float*width)(*(rng.uniform(-1,1) for _ in range(width)))
        data=bytearray(); refs=[]
        for r in range(rows):
            weights=[]
            if kind=='q8':
                for b in range(width//32):
                    d=rng.choice([0.,-.125,2**-24,1.5]); q=[rng.randrange(-128,128) for _ in range(32)]
                    data+=struct.pack('<e32b',d,*q); weights.extend(d*v for v in q)
            else:
                raw=struct.pack('<%df'%width,*(rng.uniform(-1,1) for _ in range(width))); data+=raw; weights=struct.unpack('<%df'%width,raw)
            products=[a*b for a,b in zip(weights,x)]; refs.append((math.fsum(products),math.fsum(map(abs,products))))
        for offset in (0,1,3,15):
            raw=C.create_string_buffer(b'X'*offset+data); ptr=C.byref(raw,offset)
            for f in funcs:
                y=(C.c_float*(rows+1))(*([123.]*(rows+1)))
                assert f(ptr,len(data),x,width,y,rows)==0
                for actual,(ref,scale) in zip(y,refs): assert abs(actual-ref)<=1e-6+4e-6*scale,(kind,width,actual,ref)
                assert y[rows]==123
                before=list(y); assert f(ptr,len(data)-1,x,width,y,rows)!=0; assert list(y)==before
print('M4.2.5 dispatch/reference tests passed')
