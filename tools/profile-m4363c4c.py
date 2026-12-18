#!/usr/bin/env python3
import os, subprocess, time, statistics, json
from pathlib import Path
root=Path('benches/m450/profile'); root.mkdir(parents=True,exist_ok=True)
(root/'summary.json').unlink(missing_ok=True)
model=os.environ['QWEN']
expected={'storage_lookup':308,'embedding':1,'norm_read':113,'copy':56,'norm':113,'layer_matvec':196,'rope':56,'attention':28,'residual':56,'swiglu':28,'output_matvec':1}
summary=[]
def run(exe,args,tag):
    t=time.perf_counter_ns(); p=subprocess.run([exe,model,*args],capture_output=True,text=True); elapsed=time.perf_counter_ns()-t
    (root/(tag+'.out')).write_text(p.stdout); (root/(tag+'.err')).write_text(p.stderr)
    p.check_returncode(); return p.stdout,elapsed
for mode,flags,backend in [('float',[],'halfvec'),('dual',['--dual-int8'],'dual-d4')]:
    normal='./build/validate-sequence'; prof='./build/validate-sequence-profile'
    args=flags+['--tokens','0,1,17','--logits-only']
    a,_=run(normal,args,mode+'-accuracy-normal'); b,_=run(prof,args,mode+'-accuracy-profile')
    logits=lambda s:[l for l in s.splitlines() if '_logits=' in l]
    if len(logits(a))!=3 or logits(a)!=logits(b): raise RuntimeError('logits mismatch '+mode)
    for n in (8,64):
        args=flags+['--quiet','--tokens',','.join(['17']*n)]
        samples=[]; baseline=[]; instrumented=[]
        for trial in range(4):
            for exe in ([normal,prof] if trial%2==0 else [prof,normal]):
                isprof=exe==prof
                out,elapsed=run(exe,args,f'{mode}-{n}-{trial}-'+('profile' if isprof else 'normal'))
                lines=out.splitlines()
                if lines.count('backend='+backend)!=1 or lines.count('sequence_forward=completed')!=1: raise RuntimeError('wrong backend or incomplete')
                if not isprof:
                    if trial: baseline.append(elapsed)
                    continue
                stages={}
                for line in lines:
                    if line.startswith('profile='):
                        k,c,ns=line[8:].split(',');
                        if k in stages: raise RuntimeError('duplicate stage')
                        stages[k]=(int(c),int(ns))
                counts={**{k:v*n for k,v in expected.items()},'quantize':113*n if mode=='dual' else 0,'process_scope':1,'forward_scope':1,'token_loop':1,'prepared_layers':1}
                if set(stages)!=set(counts) or any(stages[k][0]!=v or stages[k][1]<0 for k,v in counts.items()): raise RuntimeError(f'bad counts {stages}')
                loop=stages['token_loop'][1]; leaves=sum(stages[k][1] for k in [*expected,'quantize'])
                if not 0<=leaves<=loop+stages['prepared_layers'][1]<=stages['forward_scope'][1]<=stages['process_scope'][1]: raise RuntimeError('bad timing hierarchy')
                if trial: samples.append(stages); instrumented.append(elapsed)
        med=lambda xs:statistics.median(xs)
        loop=med([s['token_loop'][1] for s in samples]); print(f'\n=== {mode} n={n} ===')
        print(f'normal_ms={med(baseline)/1e6:.3f} profile_ms={med(instrumented)/1e6:.3f} overhead={med(instrumented)/med(baseline):.3f}x')
        row={'mode':mode,'n':n,'normal_ns':med(baseline),'profile_ns':med(instrumented),'stages':{}}
        for k in counts:
            ns=med([s[k][1] for s in samples]); row['stages'][k]={'calls':counts[k],'median_ns':ns}; print(f'{k:18s} {counts[k]:6d} {ns/1e6:12.3f} ms')
        rest=med([s['token_loop'][1]-sum(s[k][1] for k in [*expected,'quantize']) for s in samples]); row['unattributed_ns']=rest
        print(f'unattributed_ms={rest/1e6:.3f} ({100*rest/loop:.2f}% of median loop)'); summary.append(row)
(root/'summary.json').write_text(json.dumps(summary,indent=2))
