import argparse, ctypes as C, statistics, struct, time
p=argparse.ArgumentParser(); p.add_argument('library'); p.add_argument('--width',type=int,default=1024); p.add_argument('--rows',type=int,default=3072); p.add_argument('--repeats',type=int,default=20); a=p.parse_args()
if a.width<=0 or a.width%32 or a.rows<=0 or a.repeats<1: p.error('positive dimensions/repeats; width divisible by 32')
lib=C.CDLL(a.library); print('backend='+('neon' if lib.mt_matvec_backend() else 'scalar'))
P=C.POINTER(C.c_float); x=(C.c_float*a.width)(*([.125]*a.width)); y=(C.c_float*a.rows)()
for kind in ('q8','f32'):
    block=struct.pack('<e32b',.125,*range(-16,16)) if kind=='q8' else struct.pack('<32f',*(v*.125 for v in range(-16,16)))
    data=block*(a.width*a.rows//32); w=C.create_string_buffer(data); times={}
    for suffix in ('_scalar',''):
        f=getattr(lib,'mt_'+kind+'_matvec'+suffix); f.argtypes=[C.c_void_p,C.c_int64,P,C.c_int64,P,C.c_int64]; f.restype=C.c_int
        def run():
            if f(w,len(data),x,a.width,y,a.rows): raise RuntimeError('matvec failed')
        for _ in range(3): run()
        samples=[]
        for _ in range(a.repeats):
            t=time.perf_counter(); run(); samples.append(time.perf_counter()-t)
        t=statistics.median(samples); times[suffix]=t
        print(f'{kind}{suffix or "_dispatch"} median_ms={t*1000:.4f} weight_GB_s={len(data)/t/1e9:.3f} checksum={sum(y):.6g}')
    print(f'{kind} speedup={times["_scalar"]/times[""]:.3f}')
