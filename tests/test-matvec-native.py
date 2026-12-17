import ctypes as C
import math, random, struct, sys
lib = C.CDLL(sys.argv[1])
rng = random.Random(424)
P = C.POINTER(C.c_float)
for name in ('q8', 'f32'):
    fn = getattr(lib, 'mt_'+name+'_matvec')
    fn.argtypes = [C.c_void_p,C.c_int64,P,C.c_int64,P,C.c_int64]
    fn.restype = C.c_int
    for width in (32,64,576,1024):
        for rows in (1,3,17):
            x = (C.c_float*width)(*(rng.uniform(-2,2) for _ in range(width)))
            data = bytearray(); ref = []
            for r in range(rows):
                weights = []
                if name == 'q8':
                    for b in range(width//32):
                        d = rng.choice([0.,-2.,.125,2**-24,1.5])
                        q = [rng.randrange(-128,128) for _ in range(32)]
                        data += struct.pack('<e32b',d,*q)
                        weights.extend(d*v for v in q)
                else:
                    raw = struct.pack('<%df'%width,*(rng.uniform(-4,4) for _ in range(width)))
                    data += raw; weights = struct.unpack('<%df'%width,raw)
                products = [a*b for a,b in zip(weights,x)]
                ref.append((math.fsum(products),math.fsum(map(abs,products))))
            raw = C.create_string_buffer(b'X'+data)
            ptr = C.byref(raw,1)
            y = (C.c_float*(rows+1))(*([123.]*(rows+1)))
            assert fn(ptr,len(data),x,width,y,rows)==0
            for actual,(expected,scale) in zip(y,ref):
                assert abs(actual-expected) <= 2e-6*scale+1e-6,(name,width,actual,expected)
            assert y[rows]==123
            for args in [(ptr,len(data)-1,x,width,y,rows),(ptr,len(data),x,0,y,rows),(None,len(data),x,width,y,rows),(ptr,len(data),x,width,x,rows),(ptr,len(data),x,2**63-1,y,rows),(ptr,len(data),x,width,y,-1)]:
                before = list(y)
                assert fn(*args)!=0
                assert list(y)==before
print('M4.2.4 native matvec tests passed')
