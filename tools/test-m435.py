"""Compare identical real FP32 inputs using float and explicit INT8 kernels."""
import ast, math, os, subprocess, sys

def main():
    out = subprocess.check_output([sys.argv[1], os.environ['QWEN']], text=True)
    records = {}
    token = None
    for line in out.splitlines():
        if line.startswith('token='):
            token = int(line.split('=',1)[1])
            assert token not in records
            records[token] = {}
        elif '=[' in line:
            k,v = line.split('=',1)
            assert token is not None and k not in records[token]
            records[token][k] = ast.literal_eval(v)
        elif '_backend=' in line:
            print(line)
    assert set(records) == {0,1,17}
    worst = 0
    for token, values in records.items():
        for name in ('q','k','v','gate','up','down'):
            a,b = values[name+'_float'],values[name+'_int']
            assert len(a)==len(b) and len(a)>0 and all(math.isfinite(x) for x in a+b)
            norm = math.sqrt(math.fsum(x*x for x in a))
            assert norm > 0
            rel = math.sqrt(math.fsum((x-y)**2 for x,y in zip(a,b)))/norm
            worst = max(worst,rel)
            print(f'token={token} {name} relative_l2={rel:.9g} max_abs={max(abs(x-y) for x,y in zip(a,b)):.9g}',flush=True)
    print(f'worst_relative_l2={worst:.9g}')
    if worst > 0.01:
        raise SystemExit('activation_accuracy=failed (provisional 1% threshold)')
    print('activation_accuracy=passed')

if __name__ == '__main__': main()
