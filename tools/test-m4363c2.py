#!/usr/bin/env python3
import ctypes as C
import sys
import numpy as np
lib=C.CDLL(sys.argv[1]); P=C.c_void_p; I=C.c_int64
for mode in ('dual','outlier'):
    for op,types in [('quantize',[P,I,P,P,P,P]),('matvec',[P,I,P,P,P,P,I,P,I])]:
        f=getattr(lib,'mt_'+mode+'_'+op); f.argtypes=types; f.restype=C.c_int
ptr=lambda a:a.ctypes.data
rng=np.random.default_rng(43632)
def ref_quant(x):
    m=np.max(np.abs(x),axis=1); s=(m/127).astype(np.float32); s=np.where((m!=0)&(s==0),m.astype(np.float32),s)
    v=np.divide(x,s[:,None],out=np.zeros_like(x),where=s[:,None]!=0)
    q=np.clip(np.sign(v)*np.floor(np.abs(v)+.5),-127,127).astype(np.int8)
    return q,s
for n in (32,64,1024,3072):
    rows=19; nb=n//32
    w=rng.integers(-128,128,(rows,nb,32),dtype=np.int16).astype(np.int8)
    scales=rng.uniform(-.1,.1,(rows,nb)).astype('<f2'); scales[0,0]=np.float16(2**-24)
    raw=np.concatenate([scales.view(np.uint8).reshape(rows,nb,2),w.view(np.uint8)],axis=2)
    W=(w.astype(np.float64)*scales.astype(np.float64)[:,:,None]).reshape(rows,n)
    extreme=rng.normal(size=n).astype(np.float32); extreme[::32]=583.3047
    for x in (np.zeros(n,np.float32),np.ones(n,np.float32),extreme,rng.normal(size=n).astype(np.float32),np.full(n,np.nextafter(np.float32(0),np.float32(1)),np.float32)):
        for mode in ('dual','outlier'):
            q=np.empty(n,np.int8); d=np.empty(nb,np.float32); extra=np.empty(n if mode=='dual' else nb,np.int8 if mode=='dual' else np.uint8); s=np.empty(nb,np.float32); y=np.empty(rows,np.float32)
            quant=getattr(lib,'mt_'+mode+'_quantize'); mv=getattr(lib,'mt_'+mode+'_matvec')
            assert quant(ptr(x),n,ptr(q),ptr(d),ptr(extra),ptr(s))==0
            a=x.astype(np.float64).reshape(nb,32); normal=a.copy()
            if mode=='outlier':
                idx=np.argmax(abs(a),axis=1); rr=np.arange(nb); peak=a[rr,idx]; normal[rr,idx]=0; mask=abs(peak)>4*np.max(abs(normal),axis=1); normal[rr[~mask],idx[~mask]]=peak[~mask]
                assert np.array_equal(extra,np.where(mask,idx,255)); assert np.array_equal(s,np.where(mask,peak,0))
            qr,dr=ref_quant(normal); assert np.array_equal(q.reshape(nb,32),qr); assert np.array_equal(d,dr)
            recon=qr.astype(np.float64)*dr[:,None]
            if mode=='dual':
                qr2,dr2=ref_quant(a-recon); assert np.array_equal(extra.reshape(nb,32),qr2); assert np.array_equal(s,dr2); recon+=qr2.astype(np.float64)*dr2[:,None]
            else: recon[rr[mask],idx[mask]]+=peak[mask]
            args=[ptr(raw),raw.nbytes,ptr(q),ptr(d),ptr(extra),ptr(s),n,ptr(y),rows]
            assert mv(*args)==0
            expected=W@recon.ravel(); rounded=expected.astype(np.float32).astype(np.float64)
            err=np.linalg.norm(y.astype(np.float64)-rounded)/max(np.linalg.norm(rounded),1e-30)
            assert err<=1e-5,(mode,n,err)
            bad=args.copy(); bad[1]-=1; assert mv(*bad)==-1
            for val in (np.nan,np.inf,-np.inf):
                invalid=x.copy(); invalid[-1]=val; assert quant(ptr(invalid),n,ptr(q),ptr(d),ptr(extra),ptr(s))==-1
            assert quant(ptr(x),n-1,ptr(q),ptr(d),ptr(extra),ptr(s))==-1
    print(f'width={n} dual=passed outlier=passed')
print('native_scalar_validation=passed')
