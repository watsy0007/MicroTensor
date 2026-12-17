import ast, math, os, subprocess, sys

def run(flags):
    text = subprocess.check_output([sys.argv[1], os.environ['QWEN'], *flags], text=True)
    assert 'sequence_forward=completed' in text
    return {k: ast.literal_eval(v) for k,v in (line.split('=',1) for line in text.splitlines() if '=[' in line)}
a,b=run([]),run(['--int8'])
assert a.keys()==b.keys()
for pos in range(3):
    for suffix in ['attn_27','ffn27_input','ffn27_gate','ffn27_up','ffn27_hidden','ffn27_down','layer_27','final_norm','logits']:
        key=f'{pos}_{suffix}'; x,y=a[key],b[key]
        assert len(x)==len(y) and all(map(math.isfinite,x+y))
        nx=math.sqrt(math.fsum(t*t for t in x)); ny=math.sqrt(math.fsum(t*t for t in y))
        err=math.sqrt(math.fsum((u-v)**2 for u,v in zip(x,y)))
        cos=math.fsum(u*v for u,v in zip(x,y))/(nx*ny) if nx*ny else float(nx==ny)
        print(f'{key} rel={err/max(nx,1e-30):.8g} cosine={cos:.8g} norm_fp32={nx:.8g} norm_int8={ny:.8g} max_fp32={max(map(abs,x)):.8g} max_int8={max(map(abs,y)):.8g}')
        if suffix in ['ffn27_input','ffn27_hidden']:
            for label,z in [('fp32',x),('int8',y)]:
                ratios=[]; zeros=0
                for i in range(0,len(z),32):
                    block=z[i:i+32]; peak=max(map(abs,block)); rms=math.sqrt(math.fsum(t*t for t in block)/len(block))
                    ratios.append(peak/rms if rms else 0)
                    zeros+=sum(0<abs(t)<peak/254 for t in block)
                print(f'  {label} max_block_peak_rms={max(ratios):.6g} estimated_nonzero_round_to_zero={zeros}/{len(z)}')
print('diagnostic_completed (not an accuracy pass)')
