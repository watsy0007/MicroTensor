import ctypes as C
import pathlib, subprocess, tempfile, math
root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    lib = pathlib.Path(tmp)/'kernel.so'
    subprocess.run(['cc','-O3','-ffp-contract=off','-std=c99','-shared','-fPIC',str(root/'native/storage.c'),str(root/'native/session.c'),'-lm','-o',str(lib)],check=True)
    dll=C.CDLL(str(lib)); f=dll.mt_matmul13; ref=dll.mt_matmul_strided
    P=C.POINTER(C.c_float)
    for fn in (f,ref):
        fn.argtypes=[P,P,P]+[C.c_int64]*7; fn.restype=None
    for m in (1,2,3,4,5,7,8,16,33):
        for k in (1,3,4,7,48,63,64,65,288,768):
            for n in (1,5,17):
                for ac,br,bc in ((1,1,k),(1,1,k+3),(2,1,k+3),(1,n,1)):
                    ar=k*ac+3
                    a=(C.c_float*(m*ar))(*[((i*7)%23-11)/13 for i in range(m*ar)])
                    b=(C.c_float*((k-1)*br+(n-1)*bc+1))(*[((i*11)%31-15)/17 for i in range((k-1)*br+(n-1)*bc+1)])
                    out=(C.c_float*(m*n))(); expected=(C.c_float*(m*n))()
                    f(out,a,b,m,k,n,ar,ac,br,bc); ref(expected,a,b,m,k,n,ar,ac,br,bc)
                    for x,y in zip(out,expected):
                        if not math.isclose(x,y,rel_tol=1e-4,abs_tol=1e-4):
                            raise RuntimeError((m,k,n,ac,br,bc,x,y))
                    # Independent dot products cover the four-row kernel, tail and views.
                    if m == 5 and n == 5 and k in (3,64,65,768):
                        for i in range(m):
                            for j in range(n):
                                golden = math.fsum(a[i*ar+t*ac]*b[t*br+j*bc] for t in range(k))
                                if not math.isclose(out[i*n+j], golden, rel_tol=1e-4, abs_tol=1e-4):
                                    raise RuntimeError(('golden', k, ac, br, bc, i, j, golden, out[i*n+j]))
    print('GEMM4 native: OK')
