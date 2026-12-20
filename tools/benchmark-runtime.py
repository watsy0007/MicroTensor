#!/usr/bin/env python3
import argparse, os, subprocess, statistics, re
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('--backend',choices=['cpu','metal'],required=True)
p.add_argument('--out',type=Path,default=Path('benches/baseline/runtime'))
a=p.parse_args(); a.out.mkdir(parents=True,exist_ok=True)
exe='build/validate-runtime' if a.backend=='cpu' else 'build/macos/validate-runtime'
for model,var,precision in [('qwen','QWEN','dual'),('smol','SMOL','float')]:
    for ctx in (1,128,1024):
        for repeat in range(2):
            for mode in (('native','generated') if repeat==0 else ('generated','native')):
                args=[exe,mode]+([precision] if a.backend=='cpu' else [])+[os.environ[var],str(ctx),'32','3']
                log=a.out/f'{model}-{a.backend}-{ctx}-{mode}-{repeat}.bench.log'
                with log.open('w') as f:
                    subprocess.run(args,stdout=f,stderr=subprocess.STDOUT,env=dict(os.environ,MT_METAL_PROFILE='1'),check=True)
                print(log,flush=True)
