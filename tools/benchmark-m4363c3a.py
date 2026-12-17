#!/usr/bin/env python3
import argparse, ctypes as C, time, statistics, math
import numpy as np
p=argparse.ArgumentParser(); p.add_argument('library'); p.add_argument('--test',action='store_true'); p.add_argument('--require-sdot',action='store_true'); p.add_argument('--repeats',type=int,default=11); p.add_argument('--large',action='store_true'); p.add_argument('--density',type=float,default=1.0); a=p.parse_args(); assert 0<=a.density<=1
assert a.repeats>=3
l=C.CDLL(a.library); P=C.c_void_p; I=C.c_int64
for mode in ('dual','outlier'):
    for op,args in [('quantize',[P,I,P,P,P,P]),('matvec',[P,I,P,P,P,P,I,P,I]),('sdot',[P,I,P,P,P,P,I,P,I])]:
        f=getattr(l,'mt_'+mode+'_'+op); f.argtypes=args; f.restype=C.c_int
l.mt_activation_quantize.argtypes=[P,I,P,P]
l.mt_runtime_float_matvec.argtypes=[C.c_int,P,I,P,I,P,I]
l.mt_runtime_int_matvec.argtypes=[C.c_int,P,I,P,P,I,P,I]
sdot=l.mt_extended_sdot_available(); print(f'sdot={sdot}',flush=True)
if a.require_sdot and not sdot: raise SystemExit('SDOT unavailable')
rng=np.random.default_rng(43633); ptr=lambda x:x.ctypes.data
def ok(rc): assert rc==0,rc
def rel(x,y):
    x=x.astype(np.float64); y=y.astype(np.float64)
    return np.linalg.norm(x-y)/max(np.linalg.norm(y),1e-30)
def case(n,r,test):
    nb=n//32; raw=np.empty((r,nb,34),np.uint8)
    # Chunked generation keeps peak temporary allocation bounded.
    for start in range(0,r,256):
        z=raw[start:start+256]; shape=z.shape[:2]
        z[:,:,:2]=rng.uniform(-.1,.1,shape).astype('<f2').view(np.uint8).reshape(*shape,2)
        z[:,:,2:]=rng.integers(0,256,(*shape,32),dtype=np.uint8)
    raw[0,0,:2]=[1,0]
    y=np.empty(r+1,np.float32); y[-1]=12345
    x=rng.normal(size=n).astype(np.float32); x[np.arange(int(nb*a.density))*32]=583.3047
    inputs=[x,np.zeros(n,np.float32),np.ones(n,np.float32),rng.normal(size=n).astype(np.float32)] if test else [x]
    for x in inputs:
        funcs={}; quantizers={}; q0=np.empty(n,np.int8); d0=np.empty(nb,np.float32)
        def quant0(): ok(l.mt_activation_quantize(ptr(x),n,ptr(q0),ptr(d0)))
        quant0(); quantizers['strict']=quant0
        def fp(m): ok(l.mt_runtime_float_matvec(m,ptr(raw),raw.nbytes,ptr(x),n,ptr(y),r))
        def strict(m): ok(l.mt_runtime_int_matvec(m,ptr(raw),raw.nbytes,ptr(q0),ptr(d0),n,ptr(y),r))
        funcs['bitwise']=lambda:fp(0); funcs['strict_scalar']=lambda:strict(0)
        if sdot: funcs.update(halfvec=lambda:fp(1),strict_sdot=lambda:strict(5))
        for mode in ('dual','outlier'):
            q=np.empty(n,np.int8); d=np.empty(nb,np.float32); e=np.empty(n if mode=='dual' else nb,np.int8 if mode=='dual' else np.uint8); s=np.empty(nb,np.float32)
            def quant(mode=mode,q=q,d=d,e=e,s=s): ok(getattr(l,'mt_'+mode+'_quantize')(ptr(x),n,ptr(q),ptr(d),ptr(e),ptr(s)))
            quant(); quantizers[mode]=quant
            args=[ptr(raw),raw.nbytes,ptr(q),ptr(d),ptr(e),ptr(s),n,ptr(y),r]
            scalar=getattr(l,'mt_'+mode+'_matvec'); vec=getattr(l,'mt_'+mode+'_sdot')
            ok(scalar(*args)); ref=y[:-1].copy()
            if sdot:
                ok(vec(*args)); err=rel(y[:-1],ref); assert err<=1e-5,(mode,n,r,err)
                if not test: print(f'{mode} relative_l2_vs_scalar={err:.8g}',flush=True)
            else: assert vec(*args)==-2
            bad=args.copy(); bad[1]-=1; assert vec(*bad)==-1
            if mode=='outlier':
                old=e[0]; e[0]=32; assert vec(*args)==-1; e[0]=old
            assert y[-1]==12345
            # Capture arrays as well as pointers to retain workspace lifetime.
            funcs[mode+'_scalar']=lambda f=scalar,args=args,keep=(q,d,e,s):ok(f(*args))
            if sdot: funcs[mode+'_sdot']=lambda f=vec,args=args,keep=(q,d,e,s):ok(f(*args))
            for variant in (('dual_opt1','dual_opt2','dual_opt4') if mode=='dual' else ('outlier_branchless',)):
                f=getattr(l,'mt_'+variant); f.argtypes=scalar.argtypes; f.restype=C.c_int
                if sdot:
                    ok(f(*args)); err=rel(y[:-1],ref); assert err<=1e-5,(variant,n,r,err)
                    assert y[-1]==12345
                    if not test: print(f'{variant} relative_l2_vs_scalar={err:.8g}',flush=True)
                    funcs[variant]=lambda f=f,args=args,keep=(q,d,e,s):ok(f(*args))
                else: assert f(*args)==-2
                assert f(*bad)==-1
        if test: continue
        fp(0); ref=y[:-1].copy()
        for name,fn in funcs.items():
            fn(); print(f'{name} relative_l2_vs_float={rel(y[:-1],ref):.8g}',flush=True)
        for mode,fn in quantizers.items(): funcs[mode+'_quantize']=fn
        for mode in quantizers:
            key=mode+'_sdot' if sdot else mode+'_scalar'
            funcs[mode+'_total']=lambda q=quantizers[mode],f=funcs[key]:(q(),f())
        samples={k:[] for k in funcs}; names=list(funcs)
        for _ in range(2):
            for fn in funcs.values(): fn()
        for i in range(a.repeats):
            for k in names[i%len(names):]+names[:i%len(names)]:
                t=time.perf_counter_ns(); funcs[k](); samples[k].append(time.perf_counter_ns()-t)
        med={k:statistics.median(v) for k,v in samples.items()}
        for k,v in samples.items():
            ns=med[k]; ordered=sorted(v); gb=0 if k.endswith('_quantize') else raw.nbytes/ns
            print(f'{k} median_ms={ns/1e6:.6f} p10_ms={ordered[int(.1*(len(v)-1))]/1e6:.6f} p90_ms={ordered[math.ceil(.9*(len(v)-1))]/1e6:.6f} weight_GB_s={gb:.3f} speedup_vs_halfvec={med.get("halfvec",med["bitwise"])/ns:.3f} speedup_vs_sdot={med.get("strict_sdot",med["strict_scalar"])/ns:.3f}',flush=True)
    print(f'width={n} rows={r} bytes={raw.nbytes} completed',flush=True)
if a.test:
    for n in (32,64,96,128,160,576,1024,3072):
        for r in (1,3,19): case(n,r,True)
    print('optimized_sdot_validation=passed' if sdot else 'portable_dispatch_validation=passed (SDOT not executed)')
else:
    for n,r in [(1024,1024),(1024,2048),(1024,3072),(3072,1024),(2048,1024)]+([(1024,151936)] if a.large else []):
        print(f'benchmark width={n} rows={r}',flush=True); case(n,r,False)
