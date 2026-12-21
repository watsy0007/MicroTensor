#!/usr/bin/env python3
import argparse
import os
import subprocess
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument('--backend', choices=['cpu', 'metal'], required=True)
p.add_argument('--out', type=Path, default=Path('benches/baseline/runtime'))
p.add_argument('--model', choices=['qwen', 'smol'], nargs='+', default=['qwen', 'smol'])
p.add_argument('--contexts', type=int, nargs='+', default=[1, 128, 1024])
p.add_argument('--mode', choices=['native', 'generated', 'both'], default='both')
p.add_argument('--repeats', type=int, default=2)
p.add_argument('--trials', type=int, default=3)
p.add_argument('--decode-count', type=int, default=32)
p.add_argument('--profile', action='store_true')
p.add_argument('--logits', choices=['all', 'last'], default='all')
a = p.parse_args()
if min(a.contexts) < 1 or a.repeats < 1 or a.trials < 2 or a.decode_count < 1:
    p.error('positive contexts/repeats/decode-count and at least two trials required')
a.out.mkdir(parents=True, exist_ok=True)
exe = 'build/validate-runtime' if a.backend == 'cpu' else 'build/macos/validate-runtime'
env = dict(os.environ, MT_PREFILL_LOGITS=a.logits, MT_PROFILE=str(int(a.profile)), MT_METAL_PROFILE=str(int(a.profile)),
           MT_FFN_PLAN='planned', MT_ATTENTION_PLAN='planned', MT_LAYER_PLAN='unified', MT_GENERATED_OPS='all')


def check_profile(log, context):
    scopes = {}
    for line in log.read_text().splitlines():
        if line.startswith('profile.'):
            key, value = line.split('=', 1)
            _, scope, name = key.split('.')
            scopes.setdefault((scope, name), []).append(int(value))
    for scope, tokens, trials in [('cold', 1, 1), ('warm', 1, a.trials),
                                  ('prefill', context, a.trials), ('decode', a.decode_count, a.trials)]:
        name = 'cpu_lm_head_calls' if a.backend == 'cpu' else 'metal_command_buffers'
        expected = 1 if a.backend == 'cpu' and scope == 'prefill' and a.logits == 'last' else tokens
        if a.backend == 'metal' and scope == 'prefill' and a.logits == 'last' and env.get('MT_METAL_PREFILL', 'chunk') == 'chunk':
            expected = (context + 7) // 8
        if scopes.get((scope, name)) != [expected] * trials:
            raise RuntimeError(f'{log}: invalid {scope} token count')
        if a.backend == 'metal':
            ds = scopes.get((scope, 'metal_dispatches'), [])
            bs = scopes.get((scope, 'metal_barriers'), [])
            es = scopes.get((scope, 'metal_compute_encoders'), [])
            if not (len(ds) == len(bs) == len(es) == trials and all(d == b+e and d > 0 for d,b,e in zip(ds,bs,es))):
                raise RuntimeError(f'{log}: invalid {scope} dispatch counters')
    print('PROFILE COUNTERS: PASS', flush=True)


for model, var, precision in [('qwen', 'QWEN', 'dual'), ('smol', 'SMOL', 'float')]:
    if model not in a.model:
        continue
    for ctx in a.contexts:
        for repeat in range(a.repeats):
            modes = ('native', 'generated') if repeat % 2 == 0 else ('generated', 'native')
            for mode in modes if a.mode == 'both' else (a.mode,):
                args = [exe, mode] + ([precision] if a.backend == 'cpu' else []) + [os.environ[var], str(ctx), str(a.decode_count), str(a.trials)]
                log = a.out / f'{model}-{a.backend}-{ctx}-{mode}-{repeat}.bench.log'
                with log.open('w') as f:
                    key, default = ('MT_CPU_PREFILL', 'layer') if a.backend == 'cpu' else ('MT_METAL_PREFILL', 'chunk')
                    print(f'prefill_schedule={env.get(key, default)}', file=f, flush=True)
                    subprocess.run(args, stdout=f, stderr=subprocess.STDOUT, env=env, check=True)
                if a.profile:
                    check_profile(log, ctx)
                print(log, flush=True)
