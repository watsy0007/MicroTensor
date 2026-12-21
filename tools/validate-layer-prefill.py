#!/usr/bin/env python3
"""CPU token-major vs layer-major, including chunk tail and resumed decode."""
import os
import subprocess
import tempfile
from pathlib import Path
from logits import MODELS

with tempfile.TemporaryDirectory() as tmp:
    for name, var, vocab in MODELS:
        for mode in ('native', 'generated'):
            outputs = []
            for schedule in ('token', 'layer'):
                dest = Path(tmp) / f'{name}-{mode}-{schedule}.bin'
                subprocess.run(['build/validate-runtime', mode,
                                'dual' if name == 'qwen' else 'float',
                                os.environ[var], str(vocab)], check=True,
                               env=dict(os.environ, MT_CPU_PREFILL=schedule,
                                        MT_VALIDATE_SELECTIVE='1', MT_VALIDATE_LAYER_BATCH='1',
                                        MT_VALIDATION_BIN=str(dest), MT_GENERATED_OPS='all'))
                data = dest.read_bytes()
                size = vocab * 4
                assert len(data) == 47 * size
                rows = [data[i:i+size] for i in range(0, len(data), size)]
                assert rows[44:] == [rows[i] for i in (34, 42, 43)]
                outputs.append(data)
            assert outputs[0] == outputs[1], f'{name}/{mode}: schedule mismatch'
            print(f'{name}/{mode}: 47/47 BITWISE PASS', flush=True)
print('LAYER PREFILL: 188/188 BITWISE PASS')
