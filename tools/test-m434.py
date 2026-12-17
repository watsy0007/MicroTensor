"""Independent row decoding and FP64 accumulation; no external dependencies."""
import ast, math, os, re, struct, subprocess, sys

def run(path):
    report = subprocess.check_output([sys.argv[1], path], text=True)
    assert 'schema_validation=passed' in report
    tensors = {}
    for name, dims, kind, offset, size in re.findall(r'^([\w.]+) shape=\[([\d, ]+)\] type=(F32|Q8_0) offset=(\d+) bytes=(\d+)$', report, re.M):
        tensors[name] = (list(map(int,dims.split(','))),kind,int(offset),int(size))
    eps = float(re.search(r'epsilon = ([\d.eE+-]+)',report)[1])
    output = subprocess.check_output([sys.argv[2],path],text=True)
    actual = {k:ast.literal_eval(v) for k,v in (line.split('=',1) for line in output.splitlines() if '=[' in line)}
    def check(name, expected):
        a = actual[name]
        assert len(a)==len(expected) and all(math.isfinite(x) for x in a+expected)
        err = math.sqrt(math.fsum((x-y)**2 for x,y in zip(a,expected)))
        mag = math.sqrt(math.fsum(y*y for y in expected))
        rel = err/max(mag,1e-30)
        print(f'{name} relative_l2={rel:.9g} max_abs={max(abs(x-y) for x,y in zip(a,expected)):.9g}',flush=True)
        assert rel <= 1e-5, name
    with open(path,'rb') as f:
        def rows(name, limit=None):
            dims,kind,offset,size=tensors[name]
            d=dims[0]; n=math.prod(dims[1:]); stride=d*4 if kind=='F32' else d//32*34
            assert size==stride*n
            f.seek(offset)
            for _ in range(n if limit is None else min(n,limit)):
                raw=f.read(stride)
                if kind=='F32': yield list(struct.unpack(f'<{d}f',raw))
                else:
                    row=[]
                    for j in range(0,stride,34):
                        scale,*q=struct.unpack('<e32b',raw[j:j+34]); row.extend(scale*x for x in q)
                    yield row
        def norm(x,w):
            assert len(x)%len(w)==0
            out=[]
            for i in range(0,len(x),len(w)):
                z=x[i:i+len(w)]; scale=1/math.sqrt(math.fsum(a*a for a in z)/len(w)+eps)
                out.extend(a*scale*b for a,b in zip(z,w))
            return out
        x=norm(next(rows('token_embd.weight',1)),next(rows('blk.0.ffn_norm.weight')))
        check('input',x)
        def project(key, inp):
            name=f'blk.0.ffn_{key}.weight'
            assert tensors[name][0][0] == len(inp)
            return [math.fsum(a*b for a,b in zip(row,inp)) for row in rows(name)]
        g=project('gate',x); u=project('up',x)
        check('gate',g); check('up',u)
        def silu(a):
            e=math.exp(-abs(a))
            return a/(1+e) if a>=0 else a*e/(1+e)
        assert len(g)==len(u)
        h=[silu(a)*b for a,b in zip(g,u)]
        check('hidden',h)
        check('down',project('down',h))
    print('ffn_projection_validation=passed')

if __name__=='__main__':
    for key in ('SMOL','QWEN'):
        print(key,flush=True); run(os.environ[key])
