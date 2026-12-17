import argparse, ctypes as C, math, random, statistics, struct, time
p=argparse.ArgumentParser(); p.add_argument('library'); p.add_argument('--width',type=int,default=1024); p.add_argument('--rows',type=int,default=3072); p.add_argument('--repeats',type=int,default=20); p.add_argument('--test',action='store_true'); a=p.parse_args()
if a.width<=0 or a.width%32 or a.rows<=0 or a.repeats<1: p.error('invalid dimensions')
l=C.CDLL(a.library); F=C.POINTER(C.c_float); H=C.POINTER(C.c_uint16); I=C.c_int64
l.mt_scale_decode.argtypes=[C.c_int,H,F,I,F]; l.mt_q8_matvec_scale.argtypes=[C.c_int,C.c_void_p,I,F,I,F,I,F]
modes=[(0,'portable'),(1,'bitwise'),(3,'lut')];
if l.mt_scale_hardware_available(): modes.insert(2,(2,'hardware'))
print('backend='+('neon' if l.mt_matvec_backend() else 'scalar'), 'hardware='+str(l.mt_scale_hardware_available()))
h=(C.c_uint16*65536)(*range(65536)); lut=(C.c_float*65536)(); out=(C.c_float*65536)()
def check(rc):
    if rc: raise RuntimeError(f'native error {rc}')
check(l.mt_scale_decode(0,h,lut,len(h),None))
for m,name in modes:
    check(l.mt_scale_decode(m,h,out,len(h),lut))
    for i,(x,y) in enumerate(zip(lut,out)):
        assert (math.isnan(x) and math.isnan(y)) or struct.pack('f',x)==struct.pack('f',y),(name,i,x,y)
assert l.mt_scale_decode(99,h,out,len(h),lut)==-1
assert l.mt_scale_decode(3,h,out,len(h),None)==-1
rng=random.Random(4251); x=(C.c_float*a.width)(*[rng.uniform(-1,1) for _ in range(a.width)]); y=(C.c_float*a.rows)()
# Vary scales and signed weights; repeat a 257-block pattern to limit setup cost.
blocks=[struct.pack('<H32b',rng.randrange(0x0400,0x4000),*[rng.randrange(-128,128) for _ in range(32)]) for _ in range(257)]
n=a.width*a.rows//32; data=(b''.join(blocks)*(n//257)+b''.join(blocks[:n%257])); w=C.create_string_buffer(data); size=len(data); del data
run=lambda m:check(l.mt_q8_matvec_scale(m,w,size,x,a.width,y,a.rows,lut))
run(0); ref=list(y)
for m,name in modes:
    run(m); assert all(math.isclose(v,r,rel_tol=1e-6,abs_tol=1e-6) for v,r in zip(y,ref)),name
assert l.mt_q8_matvec_scale(3,w,size,x,a.width,y,a.rows,None)==-1
print('all 65536 scale patterns and matvec outputs passed')
if not a.test:
    # Finite positive normal scales, shuffled; avoid NaN/Inf dominating timings.
    for i in range(len(h)): h[i]=rng.randrange(0x0400,0x4000)
    def bench(fn):
        for _ in range(3): fn()
        ts=[]
        for _ in range(a.repeats):
            t=time.perf_counter(); fn(); ts.append(time.perf_counter()-t)
        return statistics.median(ts)
    for m,name in modes:
        t=bench(lambda:check(l.mt_scale_decode(m,h,out,len(h),lut)))
        print(f'scale {name} ns_per_scale={t*1e9/len(h):.3f}')
    base=None
    for m,name in modes:
        t=bench(lambda:run(m)); base=t if base is None else base
        print(f'matvec {name} median_ms={t*1000:.4f} weight_GB_s={size/t/1e9:.3f} speedup={base/t:.3f} checksum={sum(y):.8g}')
