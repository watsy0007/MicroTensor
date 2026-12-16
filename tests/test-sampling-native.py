import ctypes as C
import subprocess, tempfile, pathlib, math
root=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as d:
    so=pathlib.Path(d)/'kernels.so'
    subprocess.run(['cc','-std=c99','-Wall','-Wextra','-Werror','-shared','-fPIC',str(root/'native/kernels.c'),'-lm','-o',str(so)],check=True)
    lib=C.CDLL(str(so)); I=C.c_int64; F=C.c_float; P=C.POINTER(F)
    lib.mt_argmax.argtypes=[P,I]; lib.mt_argmax.restype=I
    lib.mt_sample.argtypes=[P,I,F,I,F,I,C.POINTER(I)]; lib.mt_sample.restype=I
    xs=[2,3,3,-1]; a=(F*4)(*xs)
    assert lib.mt_argmax(a,4)==1
    assert lib.mt_argmax(a,0)==-1
    assert lib.mt_argmax((F*2)(1,float('nan')),2)==-1
    for t,k,p in [(0,0,1),(1,0,1),(.7,2,.8),(1,1,1),(1,0,.01)]:
        t,p=F(t).value,F(p).value
        for seed in [1,42,123456,2147483646]:
            state=I(); got=lib.mt_sample(a,4,t,k,p,seed,C.byref(state))
            if t==0: assert (got,state.value)==(1,seed); continue
            ranked=sorted(range(4),key=lambda i:(-xs[i],i))[:k or 4]
            weights=[math.exp((xs[i]-max(xs))/t) for i in ranked]
            kept=[]; total=0
            for i,w in zip(ranked,weights):
                kept.append((i,w)); total+=w
                if total>=p*sum(weights): break
            nxt=16807*seed%2147483647; u=nxt/2147483647*total
            expected=kept[-1][0]
            for i,w in kept[:-1]:
                if u<w: expected=i; break
                u-=w
            assert (got,state.value)==(expected,nxt)
    assert lib.mt_sample(a,4,-1,0,1,1,C.byref(I()))==-1
print('native sampling tests passed')
