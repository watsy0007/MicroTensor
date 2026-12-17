"""Diagnostic experiment; strict INT8 acceptance remains in test-m4363.py."""
import ast, math, os, subprocess, sys

def run(flag=None):
    text=subprocess.check_output([sys.argv[1],os.environ['QWEN']]+([flag] if flag else []),text=True)
    assert 'sequence_forward=completed' in text
    return {k:ast.literal_eval(v) for k,v in (line.split('=',1) for line in text.splitlines() if '=[' in line)}

def metrics(x,y):
    assert len(x)==len(y) and x and all(map(math.isfinite,x+y))
    a=math.sqrt(math.fsum(t*t for t in x)); b=math.sqrt(math.fsum(t*t for t in y))
    e=math.sqrt(math.fsum((u-v)**2 for u,v in zip(x,y)))
    return e/max(a,1e-30), math.fsum(u*v for u,v in zip(x,y))/(a*b) if a*b else float(a==b)

p=run('--probe'); ok=True
for pos in range(3):
    for op in ('ffn_gate','ffn_up','ffn_down','output'):
        k=f'{pos}_{op}'; x,s,h=(p[k+'_'+v] for v in ('float','scalar','sdot'))
        fs,_=metrics(x,s); fh,_=metrics(x,h); sh,c=metrics(s,h)
        ok &= sh<=1e-5
        print(f'{k} float_scalar={fs:.8g} float_sdot={fh:.8g} scalar_sdot={sh:.8g} cosine={c:.8g}',flush=True)
print('same_input_kernel_check='+('passed' if ok else 'failed'),flush=True)
assert ok, 'scalar/SDOT discrepancy; investigate before ablation'
a=run()
for label,flag in [('A',None),('B','--int8'),('C','--ablate-gate'),('D','--ablate-down'),('E','--ablate-ffn'),('F','--ablate-ffn-output')]:
    b=a if flag is None else run(flag)
    assert a.keys()==b.keys()
    passed=True
    for pos in range(3):
        for suffix in ('ffn27_input','ffn27_gate','ffn27_up','ffn27_hidden','ffn27_down','layer_27','final_norm','logits'):
            k=f'{pos}_{suffix}'; r,c=metrics(a[k],b[k]); print(f'{label} {k} rel={r:.8g} cosine={c:.8g}',flush=True)
            if suffix=='logits': passed &= r<=.15 and c>=.99
    print(f'{label} logits_screen='+('passed' if passed else 'failed'),flush=True)
print('ablation_completed (not strict INT8 acceptance)')
