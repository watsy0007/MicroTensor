import os, subprocess, json
from pathlib import Path
import numpy as np
root = Path('benches/m452/session'); root.mkdir(parents=True, exist_ok=True)
summary = root/'summary.json'; summary.unlink(missing_ok=True)
base = Path('benches/m451/baseline/validate-sequence').resolve()
exe = Path('build/validate-session').resolve()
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
    ids='0,1,17'; name=model.lower()+'-'+mode
    flags=['--dual-int8'] if mode=='dual' else []
    b, ref=run([str(base),os.environ[model],*flags,'--logits-only','--tokens',ids],name+'-ref','sequence_forward=completed',vocab)
    assert len(ref)==3
    for cap in [3,32]:
        c, got=run([str(exe),os.environ[model],mode,str(cap),ids],name+'-'+str(cap),'session=completed',vocab)
        assert b==c and len(got)==6
        for i,(k,a) in enumerate(got):
            rk,r=ref[i%3]
            ok=k==rk and np.array_equal(a.view(np.uint32),r.view(np.uint32))
            rows.append(dict(model=model,mode=mode,capacity=cap,pass_index=i//3,position=i%3,passed=bool(ok)))
        print(name, 'capacity=',cap,'passed=',sum(x['passed'] for x in rows[-6:]),'/6',flush=True)
result=dict(positions=len(rows),passed=sum(x['passed'] for x in rows),results=rows)
summary.write_text(json.dumps(result,indent=2)+'\n')
print('M452 SESSION:',result['passed'],'/',result['positions'])
assert result['positions']==result['passed']==36
