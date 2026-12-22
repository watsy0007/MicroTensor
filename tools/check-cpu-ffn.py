"""Validate Smol F32 scheduling independently of the FP32 reduction order."""
import array
import math
import os
import subprocess
import tempfile
from pathlib import Path
from statistics import median
from logits import MODELS, require

_,var,vocab=next(row for row in MODELS if row[0]=='smol')

def run(mode,flag,args,**kwargs):
    env=dict(os.environ,MT_CPU_FFN_BATCH=flag,MT_CPU_PREFILL='layer',
             MT_PREFILL_LOGITS='last',MT_GENERATED_OPS='all',MT_PROFILE='0',
             MT_FFN_PLAN='planned',MT_LAYER_PLAN='unified',MT_ATTENTION_PLAN='planned',**kwargs)
    cmd=['build/validate-runtime',mode,'float',os.environ[var],*map(str,args)]
    p=subprocess.run(cmd,env=env,capture_output=True,text=True)
    require(p.returncode==0,p.stdout+p.stderr)
    if flag!='off':
        require('cpu_ffn_batch='+flag in p.stderr,'batch path did not execute')
    return p.stdout

def check(mode):
    with tempfile.TemporaryDirectory() as tmp:
        size=vocab*4
        for flag in ('off','gemv','gemm'):
            dest=Path(tmp)/flag
            run(mode,flag,[vocab],MT_VALIDATE_SELECTIVE='1',MT_VALIDATE_LAYER_BATCH='1',
                MT_VALIDATION_BIN=str(dest))
            data=dest.read_bytes()
            require(len(data)==47*size,'wrong logit count')
            if flag=='off':
                ref=data
                require(ref[44*size:]==b''.join(ref[i*size:(i+1)*size] for i in (34,42,43)),
                        'reference selective mismatch')
            if flag=='gemv':
                require(data==ref,mode+' schedule mismatch')
                print(mode,'batch GEMV 47/47 BITWISE PASS',flush=True)
            if flag!='gemm':
                continue
            require(data[:44*size]==ref[:44*size],'AllLogits changed')
            for i,label in enumerate(('35','35+8','decode'),44):
                a,b=[array.array('f',v[i*size:(i+1)*size]) for v in (ref,data)]
                norm=math.fsum(x*x for x in a)
                require(norm>0 and all(map(math.isfinite,b)),'invalid logits')
                rel=math.sqrt(math.fsum((x-y)**2 for x,y in zip(a,b))/norm)
                mx=max(abs(x-y) for x,y in zip(a,b))
                def top(row):
                    return sorted(range(vocab),key=lambda j:(-row[j],j))[:5]
                same=top(a)==top(b)
                print(f'{mode} GEMM {label} l2={rel:.5g} max={mx:.5g} top5={same}',flush=True)
                require(rel<=1e-4 and mx<=1e-3 and same,'GEMM accuracy failure')

def bench():
    samples={key:[] for key in ('off','gemv','gemm')}
    order=list(samples)
    for flag in order+order[::-1]:
        out=run('generated',flag,[128,16,3])
        def rate(key):
            vals=[float(line.split('=',1)[1]) for line in out.splitlines() if line.startswith(key+'=')]
            require(len(vals)==3 and min(vals)>0,key)
            return median(vals)
        samples[flag].append((rate('prefill_tok_s'),rate('decode_tok_s')))
    pp={}
    for flag,rows in samples.items():
        pp[flag],tg=map(median,zip(*rows))
        print(f'smol ctx=128 {flag} pp={pp[flag]:.3f} tg={tg:.3f}',flush=True)
    print('schedule=%.3fx projection=%.3fx overall=%.3fx' %
          (pp['gemv']/pp['off'],pp['gemm']/pp['gemv'],pp['gemm']/pp['off']))

if __name__=='__main__':
    for mode in ('native','generated'):
        check(mode)
    bench()
