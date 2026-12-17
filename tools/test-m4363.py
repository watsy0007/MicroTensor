"""Compare full sequence logits; provisional engineering thresholds, not quality claims."""
import ast, math, os, subprocess, sys
exe=sys.argv[1]
def run(path, flags):
    out=subprocess.check_output([exe,path,*flags],text=True)
    assert 'sequence_forward=completed' in out
    assert ('backend=vec2-hw' in out or 'backend=integer-scalar' in out) if '--int8' in flags else ('backend=halfvec' in out or 'backend=generic-float' in out)
    return {k:ast.literal_eval(v) for k,v in (line.split('=',1) for line in out.splitlines() if '=[' in line)}
a=run(os.environ['QWEN'],[]); b=run(os.environ['QWEN'],['--int8'])
assert a.keys()==b.keys() and a
for key in a:
    x,y=a[key],b[key]
    assert len(x)==len(y) and x and all(map(math.isfinite,x+y))
    xx=math.fsum(t*t for t in x); yy=math.fsum(t*t for t in y)
    rel=math.sqrt(math.fsum((u-v)**2 for u,v in zip(x,y)))/max(math.sqrt(xx),1e-30)
    cos=math.fsum(u*v for u,v in zip(x,y))/math.sqrt(xx*yy) if xx*yy else float(xx==yy)
    print(f'{key} relative_l2={rel:.8g} cosine={cos:.8g}',flush=True)
    if key.endswith('_logits'):
        top=lambda z: sorted(range(len(z)),key=lambda i:z[i],reverse=True)[:5]
        print(f'{key} fp32_top5={top(x)} int8_top5={top(y)}',flush=True)
        assert cos>=.99 and rel<=.15, key
for pos in range(3): assert f'{pos}_logits' in a
bad=subprocess.run([exe,os.environ['SMOL'],'--int8','--quiet'],capture_output=True,text=True)
assert bad.returncode!=0 and 'INT8 requires Q8_0 matrices' in bad.stdout+bad.stderr
print('int8_forward_validation=passed')
