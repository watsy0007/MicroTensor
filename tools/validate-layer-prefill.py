#!/usr/bin/env python3
"""CPU token-major vs layer-major, including chunk tail and resumed decode."""
import os
import subprocess
import tempfile
from pathlib import Path
from logits import MODELS, require

with tempfile.TemporaryDirectory() as tmp:
    for name, var, vocab in MODELS:
        for mode in ('native', 'generated'):
            outputs = []
            for schedule in ('token', 'layer', 'default'):
                dest = Path(tmp) / f'{name}-{mode}-{schedule}.bin'
                env = dict(os.environ)
                if schedule == 'default':
                    env.pop('MT_CPU_PREFILL', None)
                else:
                    env['MT_CPU_PREFILL'] = schedule
                subprocess.run(['build/validate-runtime', mode,
                                'dual' if name == 'qwen' else 'float',
                                os.environ[var], str(vocab)], check=True,
                               env=dict(env,
                                        MT_VALIDATE_SELECTIVE='1', MT_VALIDATE_LAYER_BATCH='1',
                                        MT_VALIDATION_BIN=str(dest), MT_GENERATED_OPS='all'))
                data = dest.read_bytes()
                size = vocab * 4
                require(len(data) == 47 * size, f'{dest}: expected 47 rows')
                rows = [data[i:i+size] for i in range(0, len(data), size)]
                require(rows[44:] == [rows[i] for i in (34, 42, 43)], f'{dest}: LastLogits row mismatch')
                outputs.append(data)
            require(outputs[0] == outputs[1] == outputs[2], f'{name}/{mode}: schedule mismatch')
            print(f'{name}/{mode}: 94/94 BITWISE PASS', flush=True)
print('LAYER PREFILL: 376/376 BITWISE PASS')
