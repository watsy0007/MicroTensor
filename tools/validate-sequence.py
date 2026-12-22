import argparse, os, subprocess, re
from pathlib import Path
from logits import require
p = argparse.ArgumentParser()
p.add_argument('--backend', choices=['cpu','metal'], required=True)
p.add_argument('--out', type=Path)
p.add_argument('--steps', type=int, nargs='+', default=[32,64,128])
a = p.parse_args()
if any(n <= 0 for n in a.steps) or len(set(a.steps)) != len(a.steps):
    p.error('steps must be positive and unique')
out = a.out or (Path('benches/baseline/sequence') / a.backend)
out.mkdir(parents=True, exist_ok=True)
exe = 'build/generate-gguf' if a.backend == 'cpu' else 'build/macos/generate-gguf'
for name, precision in [('QWEN','dual'),('SMOL','float')]:
    for steps in a.steps:
        results = []
        for mode in ('native','generated'):
            env = dict(os.environ, MT_KERNELS=mode, MT_GENERATED_OPS='all')
            args = [exe,os.environ[name],'--tokens','15','--steps',str(steps)] + (['--mode',precision] if a.backend == 'cpu' else ['--backend','metal'])
            r = subprocess.run(args,env=env,capture_output=True,check=True)
            stem = out / f'{name}-{steps}-{mode}'
            stem.with_suffix('.tokens').write_bytes(r.stdout)
            stem.with_suffix('.log').write_bytes(r.stderr)
            lines = r.stdout.decode().splitlines()
            require(lines and all((re.fullmatch('token=\\d+', x) for x in lines[:-1])), stem)
            require(lines[-1] in ('stop=eos', 'stop=length'), stem)
            require(len(lines) - 1 <= steps and (lines[-1] != 'stop=length' or len(lines) - 1 == steps), stem)
            require(f'kernels={mode}'.encode() in r.stderr, stem)
            results.append(r.stdout)
        require(results[0] == results[1], (name, steps, 'sequence mismatch'))
        print(name,steps,'PASS',flush=True)
print(f'SEQUENCE: {2*len(a.steps)}/{2*len(a.steps)} PASS')
