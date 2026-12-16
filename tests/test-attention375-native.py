import ctypes as C, math, pathlib, subprocess, tempfile
root=pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    lib=pathlib.Path(tmp)/'kernels.so'
    subprocess.run(['cc','-O3','-ffp-contract=off','-std=c99','-Wall','-Wextra','-Werror','-shared','-fPIC',str(root/'native/kernels.c'),'-lm','-o',str(lib)],check=True)
    f=C.CDLL(str(lib)).mt_batch_attention
    f.argtypes=[C.POINTER(C.c_float)]*5+[C.c_int64]*6
    f.restype=C.c_int64
    def arr(xs): return (C.c_float*len(xs))(*xs)
    for d in (1,3,4,7,8,15,48,49,64):
        for j in (1,2,4):
            for b,start in ((1,0),(2,3),(7,0),(3,4)):
                h,cap=4,7
                q=arr([math.sin(i*.31) for i in range(b*h*d)])
                k=arr([math.cos(i*.17) if i<(start+b)*j*d else math.nan for i in range(cap*j*d)])
                v=arr([math.sin(i*.23) if i<(start+b)*j*d else math.nan for i in range(cap*j*d)])
                o,s=arr([0]*(b*h*d)),arr([0]*cap)
                assert f(o,q,k,v,s,cap,b,h,j,d,start)==1
                for r in range(b):
                    for a in range(h):
                        g=a//(h//j); n=start+r+1
                        z=[sum(q[(r*h+a)*d+x]*k[(t*j+g)*d+x] for x in range(d))/math.sqrt(d) for t in range(n)]
                        p=[math.exp(x-max(z)) for x in z]
                        for x in range(d):
                            expected=sum(p[t]*v[(t*j+g)*d+x] for t in range(n))/sum(p)
                            assert abs(o[(r*h+a)*d+x]-expected)<1e-5
                before=list(o)
                assert f(o,q,k,v,s,cap,b,h,j,d,cap-b+1)==0 and list(o)==before
print('native batch attention tests passed')
