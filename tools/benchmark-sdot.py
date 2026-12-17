import argparse, ctypes as C, math, random, statistics, struct, time
p=argparse.ArgumentParser(); p.add_argument('library'); p.add_argument('--test',action='store_true'); p.add_argument('--require-sdot',action='store_true'); p.add_argument('--width',type=int,default=1024); p.add_argument('--rows',type=int,default=3072); p.add_argument('--repeats',type=int,default=20); a=p.parse_args()
if a.width<=0 or a.width%32 or a.rows<=0 or a.repeats<1: p.error('invalid shape/repeats')
l=C.CDLL(a.library); F=C.POINTER(C.c_float); Q=C.POINTER(C.c_int8); I=C.c_int64
l.mt_activation_quantize.argtypes=[F,I,Q,F]; l.mt_activation_matvec.argtypes=[C.c_int,C.c_void_p,I,Q,F,I,F,I]; l.mt_q8_matvec_kernel.argtypes=[C.c_int,C.c_void_p,I,F,I,F,I]; l.mt_q8_kernel_available.argtypes=[C.c_int]
l.mt_activation_matvec_kernel.argtypes=l.mt_activation_matvec.argtypes
l.mt_activation_kernel_available.argtypes=[C.c_int]
l.mt_activation_stream.argtypes=[C.c_void_p,I]; l.mt_activation_stream.restype=C.c_uint64
modes={name:i for i,name in enumerate(['integer_scalar','sdot','vec1','vec2','vec4','vec2_hw']) if l.mt_activation_kernel_available(i)}
sdot=l.mt_activation_sdot_available(); half=l.mt_q8_kernel_available(4)
if a.require_sdot and not all(i in modes.values() for i in range(1,6)): raise RuntimeError('SDOT unavailable')
print(f'sdot={sdot} halfvec={half}')
def ok(rc): assert rc==0,rc
def case(n,r,bench=False):
    rng=random.Random(4253); x=(C.c_float*n)(*[rng.uniform(-1,1) for _ in range(n)]); q=(C.c_int8*n)(); d=(C.c_float*(n//32))(); y=(C.c_float*(r+1))(); y[r]=12345
    blocks=[struct.pack('<H32b',rng.choice([0,1,0x8001,0x3400,0xb800,0x3c00]),*[rng.randrange(-128,128) for _ in range(32)]) for _ in range(257)]
    k=n*r//32; w=b''.join(blocks)*(k//257)+b''.join(blocks[:k%257]); wp=C.c_char_p(w)
    def quant(): ok(l.mt_activation_quantize(x,n,q,d))
    def integer(mode): ok(l.mt_activation_matvec_kernel(mode,wp,len(w),q,d,n,y,r))
    def fp(mode): ok(l.mt_q8_matvec_kernel(mode,wp,len(w),x,n,y,r))
    quant(); integer(0); ref=list(y)[:r]
    if sdot:
        integer(1); assert list(y)[:r]==ref
    for name,mode in modes.items():
        integer(mode)
        assert y[r]==12345
        if mode>=2:
            for i in range(r):
                bound=0.0; terms=[]
                for b in range(n//32):
                    h,*v=struct.unpack_from('<H32b',w,(i*n//32+b)*34)
                    dw=struct.unpack('<e',struct.pack('<H',h))[0]
                    products=[dw*d[b]*v[j]*q[b*32+j] for j in range(32)]
                    terms.extend(products); bound+=sum(map(abs,products))
                assert abs(y[i]-math.fsum(terms))<=1e-5*bound+1e-6
                if bench and i>=15: break
        assert l.mt_activation_matvec_kernel(mode,wp,len(w)-1,q,d,n,y,r)!=0
    fp(0); exact=list(y)[:r]; assert y[r]==12345
    if not bench:
        for j in range(n): assert abs(x[j]-q[j]*d[j//32])<=d[j//32]*.5001+1e-7
        for i in range(r):
            terms=[]; bound=0
            for b in range(n//32):
                h,*v=struct.unpack_from('<H32b',w,(i*n//32+b)*34); dw=struct.unpack('<e',struct.pack('<H',h))[0]; off=b*32
                terms.append(dw*d[b]*sum(v[j]*q[off+j] for j in range(32)))
                bound+=abs(dw)*sum(abs(v[j])*(abs(x[off+j]-q[off+j]*d[b])+1e-7) for j in range(32))
            tol=1e-5*sum(map(abs,terms))+1e-6
            assert abs(ref[i]-math.fsum(terms))<=tol
            assert abs(ref[i]-exact[i])<=bound+tol
        assert l.mt_activation_matvec(0,wp,len(w)-1,q,d,n,y,r)!=0
        return
    err=math.sqrt(sum((u-v)**2 for u,v in zip(ref,exact))/max(sum(v*v for v in exact),1e-30)); print(f'relative_l2={err:.6g} max_abs={max(abs(u-v) for u,v in zip(ref,exact)):.6g}')
    funcs={'bitwise':lambda:fp(0),'integer_scalar':lambda:integer(0),'quantize':quant}
    if half: funcs['halfvec']=lambda:fp(4)
    if sdot: funcs.update(sdot=lambda:integer(1),sdot_total=lambda:(quant(),integer(1)))
    for name,mode in modes.items():
        if mode>=2:
            funcs[name]=lambda m=mode:integer(m)
            funcs[name+'_total']=lambda m=mode:(quant(),integer(m))
    checksum=l.mt_activation_stream(wp,len(w))
    def stream(): assert l.mt_activation_stream(wp,len(w))==checksum
    funcs['stream']=stream
    samples={name:[] for name in funcs}
    for _ in range(3):
        for fn in funcs.values(): fn()
    names=list(funcs)
    for i in range(a.repeats):
        for name in names[i%len(names):]+names[:i%len(names)]:
            t=time.perf_counter_ns(); funcs[name](); samples[name].append(time.perf_counter_ns()-t)
    base=statistics.median(samples['bitwise'])
    for name,ts in samples.items():
        ns=statistics.median(ts); ordered=sorted(ts); p10=ordered[int(.1*(len(ts)-1))]; p90=ordered[math.ceil(.9*(len(ts)-1))]; print(f'{name} median_ms={ns/1e6:.6f} weight_GB_s={len(w)/ns if name!="quantize" else 0:.3f} speedup={base/ns:.3f} p10_ms={p10/1e6:.6f} p90_ms={p90/1e6:.6f}')
if a.test:
    for n in [32,64,96,128,160,576,1024]:
        for r in [1,3,17]: case(n,r)
    x=(C.c_float*32)(); q=(C.c_int8*32)(); d=(C.c_float*1)(); ok(l.mt_activation_quantize(x,32,q,d)); assert d[0]==0 and not any(q)
    x[0]=float('nan'); assert l.mt_activation_quantize(x,32,q,d)!=0
    x[0]=float('inf'); assert l.mt_activation_quantize(x,32,q,d)!=0
    x[0]=2**-149; ok(l.mt_activation_quantize(x,32,q,d)); assert d[0]*q[0]==x[0]
    assert l.mt_activation_quantize(x,31,q,d)!=0
    raw=bytes(range(37)); expected=(sum(int.from_bytes(raw[i:i+8],__import__('sys').byteorder) for i in range(0,32,8))+sum(raw[32:]))%(2**64); assert l.mt_activation_stream(raw,len(raw))==expected
    print('activation quantization, integer reference, bounds and available SDOT passed')
else: case(a.width,a.rows,True)
