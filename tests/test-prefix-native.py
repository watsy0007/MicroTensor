"""Standalone native prefix regression; run from repository root."""
import ctypes as C
import math
import os
import subprocess
import tempfile

F = C.c_float
I = C.c_int64
P = C.POINTER(F)
S = C.POINTER(I)
def floats(xs): return (F * len(xs))(*xs)
def ints(xs): return (I * len(xs))(*xs)
with tempfile.TemporaryDirectory() as tmp:
    lib = os.path.join(tmp, 'prefix.so')
    subprocess.run([os.environ.get('CC', 'cc'), '-std=c99', '-O3', '-Wall', '-Wextra', '-Werror', '-shared', '-fPIC', 'native/kernels.c', '-lm', '-o', lib], check=True)
    dll = C.CDLL(lib)
    score, soft, value = dll.mt_prefix_scores, dll.mt_prefix_softmax, dll.mt_prefix_values
    for fn in (score, value):
        fn.argtypes = [P,P,P,P,I,I,I,I,S,S]; fn.restype = I
    soft.argtypes = [P,P,P,I,I,S]; soft.restype = I
    for h,j in [(4,1),(4,2),(4,4)]:
        d,cap=3,7
        q=[(a+1)*.13 for a in range(h*d)]
        k=[math.sin(a*.7) for a in range(cap*j*d)]
        v=[math.cos(a*.4) for a in range(cap*j*d)]
        for n in [1,2,cap,3,1]:
            kk=k[:n*j*d]+[math.nan]*((cap-n)*j*d)
            vv=v[:n*j*d]+[math.nan]*((cap-n)*j*d)
            a,b,o=floats([math.nan]*(h*cap)),floats([math.nan]*(h*cap)),floats([0]*(h*d))
            slot=floats([n]); qs=ints([h*d,d,1]); ks=ints([j*d,d,1]); ps=ints([cap,1])
            assert score(a,floats(q),floats(kk),slot,h,j,d,cap,qs,ks)==1
            assert soft(b,a,slot,h,cap,ps)==1
            assert value(o,b,floats(vv),slot,h,j,d,cap,ps,ks)==1
            for head in range(h):
                group=head//(h//j)
                z=[sum(q[head*d+x]*k[(t*j+group)*d+x] for x in range(d))/math.sqrt(d) for t in range(n)]
                w=[math.exp(x-max(z)) for x in z]
                for x in range(d):
                    expected=sum(w[t]*v[(t*j+group)*d+x] for t in range(n))/sum(w)
                    assert abs(o[head*d+x]-expected)<1e-6
                assert all(math.isnan(a[head*cap+t]) and math.isnan(b[head*cap+t]) for t in range(n,cap))
            for bad in [0,-1,cap+1,1.5,math.nan,math.inf]:
                slot=floats([bad]); assert score(a,floats(q),floats(kk),slot,h,j,d,cap,qs,ks)==0
                assert soft(b,a,slot,h,cap,ps)==0
                assert value(o,b,floats(vv),slot,h,j,d,cap,ps,ks)==0
print('native prefix tests passed')
