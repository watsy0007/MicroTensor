"""Export MicroHs runtime sources without touching unchanged files."""
import os
import shutil
import sys
from pathlib import Path

src, dst = map(Path, sys.argv[1:])
if not (src / 'eval.c').is_file() or not (src / 'main.c').is_file():
    raise SystemExit(f'Invalid MicroHs runtime: {src}')
files = {p.relative_to(src): p for p in src.rglob('*')
         if p.is_file() and p.suffix != '.o'}
for rel, source in files.items():
    target = dst / rel
    if not target.is_file() or source.read_bytes() != target.read_bytes():
        target.parent.mkdir(parents=True, exist_ok=True)
        tmp = target.with_name(target.name + '.tmp')
        shutil.copyfile(source, tmp)
        os.replace(tmp, target)
if dst.exists():
    for target in dst.rglob('*'):
        if target.is_file() and target.relative_to(dst) not in files:
            target.unlink()
