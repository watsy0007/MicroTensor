"""M8.5 generated LastLogits acceptance. Run CPU and Metal separately."""
import argparse
import heapq
import json
import math
import os
from pathlib import Path
from statistics import median
import subprocess
import tempfile
from logits import MODELS, read_row, require

def compare(paths, vocab, cpu):
    labels = ['128','512','1024','decode1','decode2','reset128']
    results = []
    with paths[0].open('rb') as f, paths[1].open('rb') as g:
        for i,label in enumerate(labels):
            x,y = read_row(f,vocab),read_row(g,vocab)
            if i==0:
                first = (x.tobytes(),y.tobytes())
            if i==5:
                require(first==(x.tobytes(),y.tobytes()),'reset mismatch')
            same = x.tobytes()==y.tobytes()
            rel = mx = 0.
            top = True
            if not same:
                norm = math.fsum(a*a for a in x)
                require(norm>0,'zero reference norm')
                rel = math.sqrt(math.fsum((a-b)**2 for a,b in zip(x,y))/norm)
                mx = max(abs(a-b) for a,b in zip(x,y))
                def top5(row):
                    return heapq.nlargest(5,range(vocab),key=lambda j:(row[j],-j))
                top = top5(x)==top5(y)
            require(same or (cpu and rel<=1e-4 and mx<=1e-3 and top),
                    f'{label} bitwise={same} l2={rel} max={mx} top5={top}')
            results.append(dict(position=label,bitwise=same,l2=rel,max_abs=mx,top5=top))
        require(not f.read(1) and not g.read(1),'extra output rows')
    return results

def main(backend):
    cpu = backend=='cpu'
    root = Path('benches/m85')/backend
    root.mkdir(parents=True,exist_ok=True)
    summary = root/'summary.json'
    report = dict(status='running',backend=backend,mode='generated',models={})
    def save():
        tmp = summary.with_suffix('.tmp')
        tmp.write_text(json.dumps(report,indent=2)+'\n')
        tmp.replace(summary)
    save()
    with (root/'benchmark.log').open('w') as log:
        def note(s):
            print(s,flush=True)
            print(s,file=log,flush=True)
        try:
            for name,var,vocab in MODELS:
                if cpu and name!='smol':
                    continue
                model = report['models'][name] = dict(performance={})
                cmd = (['build/validate-runtime','generated','float'] if cpu else
                       ['build/macos/validate-runtime','generated'])+[os.environ[var]]
                def run(on,args,profile=False,dest=None):
                    env = dict(os.environ, MT_CPU_PREFILL='layer',MT_METAL_PREFILL='chunk',
                               MT_CPU_FFN_BATCH='gemm' if cpu and on else 'off',
                               MT_METAL_FFN_BATCH='1' if not cpu and on else '0',
                               MT_FFN_PLAN='planned',MT_ATTENTION_PLAN='planned',MT_LAYER_PLAN='unified',
                               MT_GENERATED_OPS='all',MT_PREFILL_LOGITS='last',
                               MT_PROFILE=str(int(profile)),MT_METAL_PROFILE=str(int(profile)))
                    if dest:
                        env.update(MT_VALIDATE_SELECTIVE='ffn-long',MT_VALIDATION_BIN=str(dest))
                    note(f'{name} batch={on} args={args} profile={profile}')
                    p=subprocess.run(cmd+list(map(str,args)),env=env,text=True,capture_output=True)
                    print(p.stdout,p.stderr,file=log,flush=True)
                    require(p.returncode==0,f'process failed, see {log}\n{p.stderr[-500:]}')
                    marker='cpu_ffn_batch=gemm' if cpu else 'metal_ffn_batch=8'
                    require((marker in p.stderr)==bool(on),'unexpected batch path')
                    if dest:
                        require('FFN LONG: PASS' in p.stdout,'rebuild validation executable')
                    return p.stdout.splitlines()

                with tempfile.TemporaryDirectory() as td:
                    paths=[Path(td)/str(i) for i in range(2)]
                    for i,path in enumerate(paths):
                        run(i,[vocab],dest=path)
                    rows=model['accuracy']=compare(paths,vocab,cpu)
                    note(f"{name} 6/6 PASS max_l2={max(r['l2'] for r in rows):.4g} max_abs={max(r['max_abs'] for r in rows):.4g}")
                def metric(lines,key,count):
                    vals=[float(s.split('=',1)[1]) for s in lines if s.startswith(key+'=')]
                    require(len(vals)==count and all(math.isfinite(v) and v>0 for v in vals),key)
                    return median(vals)
                counters=[]
                for i in (0,1):
                    lines=run(i,[128,4,2],True)
                    def val(key):
                        return metric(lines,'profile.prefill.'+key,2)
                    if cpu:
                        calls=val('cpu_ffn_down_calls')
                        require(val('cpu_ffn_gate_up_calls')==2*calls,'gate/up count')
                        val('cpu_ffn_down_ns')
                        val('cpu_ffn_gate_up_ns')
                    else:
                        require(val('metal_command_buffers')==16,'chunk count')
                        calls=val('metal_dispatches')
                    counters.append(calls)
                require(counters[0]==32*counters[1] if cpu else counters[0]>counters[1],'batch counters')
                model['ffn_down_calls' if cpu else 'dispatches']=counters
                note(f'{name} profile PASS {counters}')
                save()
                for context in (128,512,1024):
                    samples=[[],[]]
                    for i in (0,1,1,0):
                        lines=run(i,[context,16,2])
                        samples[i].append([metric(lines,key+'_tok_s',2) for key in ('prefill','decode')])
                    (a,b),(c,d)=[list(map(median,zip(*group))) for group in samples]
                    model['performance'][str(context)]=dict(samples=samples,pp_ratio=c/a,tg_ratio=d/b)
                    note(f'{name} ctx={context} pp={a:.2f}->{c:.2f} ({c/a:.3f}x) tg={b:.2f}->{d:.2f} ({d/b:.3f}x)')
                    save()
            report['status']='correctness_and_profile_pass'
            note('M8.5 correctness and profile PASS. Review throughput ratios separately.')
        except BaseException as e:
            report.update(status='incomplete',error=str(e))
            raise
        finally:
            save()

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--backend',required=True,choices=['cpu','metal'])
    main(parser.parse_args().backend)
