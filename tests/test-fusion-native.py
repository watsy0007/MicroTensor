import ctypes as C
import pathlib, subprocess, tempfile, math, struct, os
root=pathlib.Path(__file__).resolve().parents[1]
P=C.POINTER(C.c_float); I=C.c_int64; IP=C.POINTER(I)
with tempfile.TemporaryDirectory() as tmp:
    libs=[]
    for name,flags in [('fast',[]),('ref',['-DMT_DISABLE_FUSION374'])]:
        path=pathlib.Path(tmp)/(name+'.so')
        subprocess.run([os.environ.get('CC','cc'),'-std=c99','-O3','-ffp-contract=off','-Wall','-Wextra','-Werror','-shared','-fPIC',*flags,str(root/'native/storage.c'),str(root/'native/session.c'),'-lm','-o',str(path)],check=True)
        f=C.CDLL(str(path)).mt_fuse_slots
        f.argtypes=[P,C.POINTER(P),I,I,IP,IP,I,P]; f.restype=None; libs.append(f)
    for n in (1,3,4,17,288,768,12288):
        x=(C.c_float*n)(*[((i*13)%101-50)/3 for i in range(n)])
        y=(C.c_float*n)(*[((i*7)%29+1)/11 for i in range(n)])
        for scalar in (1.,2.,0.5):
            one=(C.c_float*1)(scalar); slots=(P*3)(x,one,y)
            silu=[(9,0),(10,1),(9,0),(1,0),(2,0),(5,0),(8,0)]
            cases=[silu,silu+[(9,2),(7,0)],silu[:2]+[(9,2)]+silu[3:],[(0,0),(9,2),(7,0)]]
            cases += [[(9,0),(9,2),(op,0)] for op in (5,6,7,8)]
            for seq in cases:
                dims=(I*1)(n); code=(I*(3*len(seq)))(*[v for op,idx in seq for v in (op,idx,1 if op in (0,9) else 0)])
                outputs=[]
                for f in libs:
                    out=(C.c_float*n)(); stack=(C.c_float*len(seq))(); f(out,slots,n,1,dims,code,len(seq),stack); outputs.append(bytes(out))
                assert outputs[0]==outputs[1],(n,scalar,seq)
    print('fusion native A/B: OK')
