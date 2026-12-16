import ctypes as C
import pathlib, subprocess, tempfile, math, os, shlex
root = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    lib = pathlib.Path(tmp)/'kernel.so'
    subprocess.run([os.environ.get('CC','cc'),*shlex.split(os.environ.get('MT_TEST_FLAGS','')),'-O3','-ffp-contract=off','-std=c99','-shared','-fPIC',str(root/'native/storage.c'),str(root/'native/session.c'),'-lm','-o',str(lib)],check=True)
    dll=C.CDLL(str(lib)); f=dll.mt_matmul13; ref=dll.mt_matmul_strided
    P=C.POINTER(C.c_float)
    for fn in (f,ref):
        fn.argtypes=[P,P,P]+[C.c_int64]*7; fn.restype=None
    for m in (1,2,3,4,5,7,8,16,33):
        for k in (1,3,4,7,48,63,64,65,288,768):
            for n in (1,2,3,4,5,16,17):
                for ac,br,bc in ((1,1,k),(1,1,k+3),(2,1,k+3),(1,n,1)):
                    ar=k*ac+3
                    a=(C.c_float*(m*ar))(*[((i*7)%23-11)/13 for i in range(m*ar)])
                    b=(C.c_float*((k-1)*br+(n-1)*bc+1))(*[((i*11)%31-15)/17 for i in range((k-1)*br+(n-1)*bc+1)])
                    out=(C.c_float*(m*n))(); expected=(C.c_float*(m*n))()
                    f(out,a,b,m,k,n,ar,ac,br,bc); ref(expected,a,b,m,k,n,ar,ac,br,bc)
                    for x,y in zip(out,expected):
                        assert math.isclose(x,y,rel_tol=1e-4,abs_tol=1e-4),(m,k,n,ac,br,bc,x,y)
    print('GEMM42 native: OK')
