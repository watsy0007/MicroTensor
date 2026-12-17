#!/usr/bin/env python3
"""Offline FP64 algorithm lab. Requires NumPy; never modifies GGUF."""
import ast, os, re, subprocess, sys, argparse
import numpy as np

POLICIES=['Q0','Q1-r4','Q1-r8','Q1-r16','Q2','Q3a','Q3b']
def quant(x, width=32):
    b=x.reshape(-1,width); s=np.max(np.abs(b),axis=1,keepdims=True)/127
    v=np.divide(b,s,out=np.zeros_like(b),where=s!=0)
    q=np.clip(np.sign(v)*np.floor(np.abs(v)+.5),-127,127)
    return (q*s).reshape(-1)
def reconstruct(x,p):
    if p=='Q0': return quant(x),0
    if p=='Q2':
        a=quant(x); return a+quant(x-a),0
    if p in ('Q3a','Q3b'): return quant(x,16 if p=='Q3a' else 8),0
    b=x.reshape(-1,32).copy(); idx=np.argmax(np.abs(b),axis=1); rows=np.arange(len(b)); peak=b[rows,idx].copy()
    b[rows,idx]=0; second=np.max(np.abs(b),axis=1)
    mask=(np.abs(peak)>0)&(np.abs(peak)>int(p.split('r')[1])*second)
    b[rows[~mask],idx[~mask]]=peak[~mask]
    a=quant(b.reshape(-1)).reshape(-1,32); a[rows[mask],idx[mask]]=peak[mask]
    return a.reshape(-1),int(mask.sum())
def rel(a,b): return float(np.linalg.norm(a-b)/max(np.linalg.norm(a),1e-30))
def cosine(a,b):
    n=np.linalg.norm(a)*np.linalg.norm(b); return float(np.dot(a,b)/n) if n else float(np.array_equal(a,b))
def silu(x): return x/(1+np.exp(-np.clip(x,-700,700)))
def activation(x,p):
    y,n=reconstruct(x,p); mask=np.ones(len(x),dtype=bool); mask[np.arange(0,len(x),32)+np.argmax(np.abs(x.reshape(-1,32)),axis=1)]=False
    return y, f'act_rel={rel(x,y):.8g} nonpeak_rel={rel(x[mask],y[mask]):.8g} zeros={np.count_nonzero((x!=0)&(y==0))}/{len(x)} outliers={n}'
def selftest():
    for x in [np.zeros(32),np.ones(32),np.r_[583.,np.linspace(-2,2,31)],np.random.default_rng(7).normal(size=3072)]:
        for p in POLICIES:
            y,n=reconstruct(x,p); assert y.shape==x.shape and np.isfinite(y).all()
            if p.startswith('Q1'): assert n<=len(x)//32
        assert rel(x,reconstruct(x,'Q2')[0])<=rel(x,reconstruct(x,'Q0')[0])+1e-14
    x=np.r_[583.,np.linspace(-2,2,31)]; y,n=reconstruct(x,'Q1-r8'); assert n==1 and y[0]==x[0] and rel(x[1:],y[1:])<.01
    print('synthetic_validation=passed',flush=True)

def main():
    ap=argparse.ArgumentParser(); ap.add_argument('inspector',nargs='?'); ap.add_argument('forward',nargs='?'); ap.add_argument('--self-test',action='store_true'); ap.add_argument('--full-output',action='store_true'); args=ap.parse_args(); selftest()
    if args.self_test: return
    path=os.environ['QWEN']; report=subprocess.check_output([args.inspector,path],text=True); assert 'schema_validation=passed' in report
    tensors={name:(list(map(int,dims.split(','))),kind,int(off),int(size)) for name,dims,kind,off,size in re.findall(r'^([\w.]+) shape=\[([\d, ]+)\] type=(F32|Q8_0) offset=(\d+) bytes=(\d+)$',report,re.M)}
    last=int(re.search(r'blocks = (\d+)',report)[1])-1
    def run(flags):
        text=subprocess.check_output([args.forward,path,*flags],text=True); assert 'sequence_forward=completed' in text
        return {k:np.asarray(ast.literal_eval(v),dtype=np.float64) for k,v in (line.split('=',1) for line in text.splitlines() if '=[' in line)}
    a,b=run([]),run(['--int8']); assert a.keys()==b.keys()
    raw=np.memmap(path,mode='r',dtype=np.uint8)
    def project(name,inputs,ids=None):
        dims,kind,off,size=tensors[name]; d,n=dims; assert kind=='Q8_0' and size==n*d//32*34 and off+size<=len(raw)
        mat=raw[off:off+size].reshape(n,d//32,34); ids=np.arange(n) if ids is None else ids
        X=np.stack(inputs,axis=1); assert X.shape[0]==d and np.isfinite(X).all(); out=[]
        for start in range(0,len(ids),128):
            chunk=mat[ids[start:start+128]]; scales=chunk[:,:,:2].copy().view('<f2').reshape(len(chunk),-1).astype(np.float64)
            w=(chunk[:,:,2:].view(np.int8).astype(np.float64)*scales[:,:,None]).reshape(len(chunk),d)
            out.append(w@X)
        y=np.concatenate(out,axis=0); assert np.isfinite(y).all(); return y.T
    prefix=f'blk.{last}.ffn_'; outname='output.weight' if 'output.weight' in tensors else 'token_embd.weight'
    for pos in range(3):
        for label,data in [('float',a),('int8',b)]:
            k=f'{pos}_ffn27_'; x=data[k+'input']; h=data[k+'hidden']; z=data[f'{pos}_final_norm']; residual=data[f'{pos}_attn_{last}']
            xx=[x]; hh=[h]; zz=[z]
            for p in POLICIES:
                for tag,v,arr in [('input',x,xx),('hidden',h,hh),('output',z,zz)]:
                    y,stats=activation(v,p); arr.append(y); print(f'{pos} {label} {p} {tag} {stats}',flush=True)
            g=project(prefix+'gate.weight',xx); u=project(prefix+'up.weight',xx); hidden=silu(g)*u
            # Local reference uses identical input; end-to-end FFN quantizes newly computed hidden.
            chain=[hidden[0]]+[reconstruct(hidden[i],p)[0] for i,p in enumerate(POLICIES,1)]
            down=project(prefix+'down.weight',hh+chain); split=len(hh); local=down[:split]; joint=down[split:]
            vocab=tensors[outname][0][1]; ids=None if args.full_output else np.unique(np.r_[np.linspace(0,vocab-1,2048,dtype=int),np.argsort(a[f'{pos}_logits'])[-32:],np.argsort(b[f'{pos}_logits'])[-32:]])
            logits=project(outname,zz,ids)
            print(f'{pos} {label} output_rows={logits.shape[1]} vocab={vocab}',flush=True)
            for i,p in enumerate(POLICIES,1):
                print(f'{pos} {label} {p} gate_rel={rel(g[0],g[i]):.8g} up_rel={rel(u[0],u[i]):.8g} swiglu_rel={rel(hidden[0],hidden[i]):.8g} down_same_rel={rel(local[0],local[i]):.8g} ffn_joint_rel={rel(joint[0],joint[i]):.8g} residual_rel={rel(residual+joint[0],residual+joint[i]):.8g} output_rel={rel(logits[0],logits[i]):.8g} output_cos={cosine(logits[0],logits[i]):.8g}',flush=True)
    print('quant_lab_completed (local FP64 experiments, not full forward acceptance)')
if __name__=='__main__': main()
