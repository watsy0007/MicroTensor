import os, subprocess, json, argparse
from pathlib import Path
import numpy as np
parser = argparse.ArgumentParser()
parser.add_argument('--baseline', type=Path, required=True)
args = parser.parse_args()
if not args.baseline.is_file() or not os.access(args.baseline, os.X_OK):
    parser.error('Historical baseline executable missing or not executable')
root = Path('benches/runtime/prefill'); root.mkdir(parents=True, exist_ok=True)
summary = root/'summary.json'; summary.unlink(missing_ok=True)
base = args.baseline.resolve()
exe = Path('build/validate-prefill').resolve()
rows = []
def run(cmd, name, marker, vocab):
    with (root/(name+'.out')).open('w') as out, (root/(name+'.err')).open('w') as err:
        subprocess.run(cmd, stdout=out, stderr=err, check=True)
    lines = (root/(name+'.out')).read_text().splitlines()
    assert marker in lines
    backend = [x for x in lines if x.startswith('backend=')]
    assert len(backend)==1, backend
    result=[]
    for line in lines:
        k, sep, v = line.partition('=')
        if sep and k.endswith('_logits'):
            a=np.asarray(json.loads(v),dtype=np.float32)
            assert a.shape==(vocab,) and np.isfinite(a).all()
            result.append((k,a))
    return backend,result
for model,mode,vocab in [('QWEN','float',151936),('QWEN','dual',151936),('SMOL','float',49152)]:
    flags=['--dual-int8'] if mode=='dual' else []
    name=model.lower()+'-'+mode
    path=os.environ[model]
    def reference(ts, label):
        return run([str(base),path,*flags,'--logits-only','--tokens',','.join(map(str,ts))],name+'-'+label,'sequence_forward=completed',vocab)
    b0, ref0=reference([0,1,17], 'session-ref')
    assert len(ref0)==3
    for cap0 in [3,32]:
        c0, got0=run([str(Path('build/validate-session').resolve()),path,mode,str(cap0),'0,1,17'],name+'-session-'+str(cap0),'session=completed',vocab)
        assert c0==b0 and len(got0)==6
        assert all(k==rk and np.array_equal(a.view(np.uint32),r.view(np.uint32)) for (k,a),(rk,r) in zip(got0,ref0*2))
    b, short=reference([42,17,0],'short-ref')
    for n,cap in [(8,8),(32,128),(128,512)]:
        ts=[(i*7919+17)%vocab for i in range(n)]
        rb, ref=reference(ts,str(n)+'-ref')
        assert rb==b and len(ref)==n and len(short)==3
        c, got=run([str(exe),path,mode,str(cap),','.join(map(str,ts))],name+'-'+str(cap),'prefill=completed',vocab)
        expected=ref+short+ref
        assert b==c and len(got)==len(expected)
        start=len(rows)
        for i,((k,a),(rk,r)) in enumerate(zip(got,expected)):
            ok=k==rk and np.array_equal(a.view(np.uint32),r.view(np.uint32))
            rows.append(dict(model=model,mode=mode,capacity=cap,length=n,index=i,passed=bool(ok)))
        print(name,'length=',n,'capacity=',cap,'passed=',sum(x['passed'] for x in rows[start:]),'/',len(expected),flush=True)
result=dict(session_positions=36, session_passed=36, positions=len(rows),passed=sum(x['passed'] for x in rows),results=rows)
summary.write_text(json.dumps(result,indent=2)+'\n')
print('PREFILL:',result['passed'],'/',result['positions'])
assert result['positions']==result['passed']==1035
