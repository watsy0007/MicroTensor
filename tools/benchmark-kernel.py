import argparse, ctypes as C, math, random, statistics, struct, time
p=argparse.ArgumentParser(); p.add_argument('library'); p.add_argument('--width',type=int,default=1024); p.add_argument('--rows',type=int,default=3072); p.add_argument('--repeats',type=int,default=20); p.add_argument('--test',action='store_true'); a=p.parse_args()
if a.width<=0 or a.width%32 or a.rows<=0 or a.repeats<1: p.error('invalid dimensions')
l=C.CDLL(a.library); F=C.POINTER(C.c_float); I=C.c_int64; args=[C.c_void_p,I,F,I,F,I]
for name in ['mt_q8_matvec','mt_q8_matvec_scalar','mt_f32_matvec']: getattr(l,name).argtypes=args
l.mt_q8_matvec_kernel.argtypes=[C.c_int]+args; l.mt_q8_kernel_available.argtypes=[C.c_int]
modes=[(i,n) for i,n in enumerate(['bitwise','rows2','rows4','split2','halfvec']) if l.mt_q8_kernel_available(i)]
print('backend='+('neon' if l.mt_matvec_backend() else 'scalar'), 'kernels='+','.join(n for i,n in modes))
def check(rc):
    if rc: raise RuntimeError(f'native error {rc}')
def fixture(width,rows):
    rng=random.Random(4252); x=(C.c_float*width)(*[rng.uniform(-1,1) for _ in range(width)])
    blocks=[]; floats=[]
    for _ in range(257):
        h=rng.choice([0,1,0x8001,0x0400,0x3400,0xb800,0x3c00,rng.randrange(0x0400,0x4000)])
        d=struct.unpack('<e',struct.pack('<H',h))[0]; q=[rng.randrange(-128,128) for _ in range(32)]
        blocks.append(struct.pack('<H32b',h,*q)); floats.append(struct.pack('<32f',*[d*v for v in q]))
    n=width*rows//32
    def pack(bs): return b''.join(bs)*(n//257)+b''.join(bs[:n%257])
    return x,pack(blocks),pack(floats)
def run_case(width,rows,bench=False):
    x,w,f=fixture(width,rows); y=(C.c_float*(rows+1))(); y[rows]=12345
    def run(i): check(l.mt_q8_matvec_kernel(i,w,len(w),x,width,y,rows))
    check(l.mt_q8_matvec_scalar(w,len(w),x,width,y,rows)); ref=list(y)[:rows]
    # Cancellation-safe bound using sum of absolute products per row.
    bounds=[]
    if not bench:
        for r in range(rows):
            vals=struct.unpack_from('<'+str(width)+'f',f,r*width*4)
            bounds.append(1e-5*math.fsum(abs(v*t) for v,t in zip(vals,x))+1e-6)
    else: bounds=[1e-3+abs(v)*0.002 for v in ref]
    for i,n in modes:
        run(i); assert all(abs(v-r)<=b for v,r,b in zip(y,ref,bounds)),(width,rows,n)
        assert y[rows]==12345
    run(0); baseline=list(y); check(l.mt_q8_matvec(w,len(w),x,width,y,rows)); assert list(y)==baseline
    for i in range(5):
        assert l.mt_q8_matvec_kernel(i,w,len(w)-1,x,width,y,rows)==-1
        assert l.mt_q8_matvec_kernel(i,w,len(w),x,width,x,rows)==-1
    assert l.mt_q8_matvec_kernel(99,w,len(w),x,width,y,rows)==-1
    check(l.mt_f32_matvec(f,len(f),x,width,y,rows)); assert all(abs(v-r)<=b for v,r,b in zip(y,ref,bounds))
    if bench:
        funcs=[(n,lambda i=i:run(i),len(w)) for i,n in modes]+[('f32',lambda:check(l.mt_f32_matvec(f,len(f),x,width,y,rows)),len(f))]
        times={n:[] for n,_,_ in funcs}
        for _,fn,_ in funcs: fn()
        for j in range(a.repeats):
            for n,fn,_ in funcs[j%len(funcs):]+funcs[:j%len(funcs)]:
                t=time.perf_counter(); fn(); times[n].append(time.perf_counter()-t)
        base=statistics.median(times['bitwise'])
        for n,fn,size in funcs:
            t=statistics.median(times[n]); fn(); print(f'{n} median_ms={t*1000:.4f} weight_GB_s={size/t/1e9:.3f} speedup={base/t:.3f} checksum={sum(y[:rows]):.8g}')
for width in [32,64,96,576,1024]:
    for rows in [1,2,3,4,5,17]: run_case(width,rows)
print('kernel correctness, tails, bounds and production dispatch passed')
if not a.test: run_case(a.width,a.rows,True)
