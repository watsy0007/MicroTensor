#!/usr/bin/env python3
"""Compare ordinary text against a local Hugging Face tokenizer.json (test only)."""
import argparse
import ast
import subprocess
from tokenizers import Tokenizer

p = argparse.ArgumentParser()
p.add_argument('model')
p.add_argument('reference', help='matching tokenizer.json')
p.add_argument('--binary', default='build/generate-gguf')
a = p.parse_args()
ref = Tokenizer.from_file(a.reference)
cases = ['Hello world', 'Once upon a time', 'Hello, world!', '123456789',
         "I'm learning AI.", '你好，世界！', 'MicroTensor 🚀', 'café', 'cafe\u0301',
         'a  b', 'a\n\nb\r\n', '  trailing  ', '１２３', 'I\'M here', '']
failed = 0
for s in cases:
    expected = ref.encode(s, add_special_tokens=False).ids
    actual = ast.literal_eval(subprocess.check_output([a.binary, a.model, '--encode', s], text=True).strip().splitlines()[-1])
    ok = actual == expected
    failed += not ok
    print(repr(s), 'PASS' if ok else 'FAIL', actual, '' if ok else f'expected={expected}')
print(f'TOKENIZER: {len(cases)-failed}/{len(cases)}')
raise SystemExit(bool(failed))
