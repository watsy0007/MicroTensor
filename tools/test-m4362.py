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
        assert rel <= 1e-3, name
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
        hd = int(re.search(r'headDim = (\d+)',report)[1])
        heads = int(re.search(r'heads = (\d+)',report)[1])
        kv = int(re.search(r'kvHeads = (\d+)',report)[1])
        blocks = int(re.search(r'blocks = (\d+)',report)[1])
        def project(name, inp):
            assert tensors[name][0][0] == len(inp)
            return [math.fsum(a*b for a,b in zip(row,inp)) for row in rows(name)]
        def add(a,b):
            assert len(a)==len(b)
            return [x+y for x,y in zip(a,b)]
        def silu(a):
            e=math.exp(-abs(a))
            return a/(1+e) if a>=0 else a*e/(1+e)
        theta=float(re.search(r'ropeTheta = ([\d.eE+-]+)',report)[1])
        qwen='architecture = Qwen3' in report
        def rope(x,pos):
            y=x.copy()
            for h in range(len(x)//hd):
                for j in range(hd//2):
                    a,b=(j,j+hd//2) if qwen else (2*j,2*j+1)
                    a+=h*hd; b+=h*hd
                    angle=pos*theta**(-2*j/hd)
                    c,t=math.cos(angle),math.sin(angle)
                    y[a],y[b]=x[a]*c-x[b]*t,x[a]*t+x[b]*c
            return y
        cache=[[] for _ in range(blocks)]
        for pos,token in enumerate((0,1,17)):
            def verify(name,x): check(f'{pos}_{name}',x)
            x=list(rows('token_embd.weight',token+1))[-1]; verify('embedding',x)
            for i in range(blocks):
                p=f'blk.{i}.'
                z=norm(x,next(rows(p+'attn_norm.weight')))
                q=project(p+'attn_q.weight',z); k=project(p+'attn_k.weight',z); v=project(p+'attn_v.weight',z)
                if qwen:
                    q=norm(q,next(rows(p+'attn_q_norm.weight')))
                    k=norm(k,next(rows(p+'attn_k_norm.weight')))
                q,k=rope(q,pos),rope(k,pos)
                cache[i].append((k,v))
                a=[]
                for h in range(heads):
                    base=h//(heads//kv)*hd
                    scores=[math.fsum(q[h*hd+j]*kk[base+j] for j in range(hd))/math.sqrt(hd) for kk,_ in cache[i]]
                    weights=[math.exp(t-max(scores)) for t in scores]
                    a.extend(math.fsum(w*vv[base+j] for w,(_,vv) in zip(weights,cache[i]))/math.fsum(weights) for j in range(hd))
                x=add(x,project(p+'attn_output.weight',a)); verify(f'attn_{i}',x)
                z=norm(x,next(rows(p+'ffn_norm.weight')))
                g=project(p+'ffn_gate.weight',z); u=project(p+'ffn_up.weight',z)
                x=add(x,project(p+'ffn_down.weight',[silu(a)*b for a,b in zip(g,u)])); verify(f'layer_{i}',x)
            x=norm(x,next(rows('output_norm.weight'))); verify('final_norm',x)
            verify('logits',project('output.weight' if 'output.weight' in tensors else 'token_embd.weight',x))
    print('sequence_forward_validation=passed',flush=True)

if __name__=='__main__':
    for key in ('SMOL','QWEN'):
        print(key,flush=True); run(os.environ[key])
