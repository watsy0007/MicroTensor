"""Compare chunk and opt-in FFN8 in fresh processes. Retain no logits."""
import os
from pathlib import Path
from statistics import median
import subprocess
import tempfile
from logits import MODELS, require

def run(var, mode, flag, args, **settings):
    env = dict(os.environ, MT_METAL_FFN_BATCH=str(flag), MT_METAL_PREFILL='chunk',
               MT_LAYER_PLAN='unified', MT_FFN_PLAN='planned', MT_ATTENTION_PLAN='planned',
               MT_GENERATED_OPS='all', MT_PREFILL_LOGITS='last', **settings)
    cmd = ['build/macos/validate-runtime', mode, os.environ[var], *map(str,args)]
    proc = subprocess.run(cmd, env=env, capture_output=True, text=True)
    if proc.returncode:
        raise RuntimeError(proc.stdout + proc.stderr)
    require(('metal_ffn_batch=8' in proc.stderr) == bool(flag), 'wrong build or FFN flag')
    return proc.stdout

def check(name,var,vocab,mode):
    with tempfile.TemporaryDirectory() as root:
        size = vocab*4
        for flag in (0,1):
            dest = Path(root)/str(flag)
            run(var, mode, flag, [vocab], MT_VALIDATE_SELECTIVE='1',
                MT_VALIDATE_LAYER_BATCH='1', MT_VALIDATION_BIN=str(dest))
            data = dest.read_bytes()
            require(len(data)==47*size, 'invalid logit count')
            if flag==0:
                baseline=data
            for i in range(47):
                ref=i if i<44 else (34,42,43)[i-44]
                require(data[i*size:(i+1)*size]==baseline[ref*size:(ref+1)*size],
                        f'{name}/{mode} FFN={flag} row {i} differs from reference {ref}')
        print(f'{name} {mode} 47 rows BITWISE PASS', flush=True)

def bench(name,var):
    results=[[],[]]
    for flag in (0,1,1,0):
        out=run(var,'generated',flag,[128,16,3], MT_PROFILE='1',MT_METAL_PROFILE='1')
        def metric(key):
            values=[float(s.split('=',1)[1]) for s in out.splitlines() if s.startswith(key+'=')]
            require(len(values)==3 and min(values)>0,key)
            return median(values)
        require(metric('profile.prefill.metal_command_buffers')==16,'unexpected chunk count')
        results[flag].append([metric(k) for k in ('prefill_tok_s','decode_tok_s','profile.prefill.metal_dispatches')])
    a,b=([median(v) for v in zip(*rows)] for rows in results)
    require(b[2]<a[2], 'FFN8 did not reduce dispatches')
    print(f'{name} ctx=128 pp={a[0]:.2f}->{b[0]:.2f} ({b[0]/a[0]:.3f}x) '
          f'tg={a[1]:.2f}->{b[1]:.2f} dispatch={a[2]:.0f}->{b[2]:.0f}',flush=True)

if __name__=='__main__':
    for name,var,vocab in MODELS:
        for mode in ('native','generated'):
            check(name,var,vocab,mode)
    for name,var,_ in MODELS:
        bench(name,var)
