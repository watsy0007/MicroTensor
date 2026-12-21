#!/usr/bin/env python3
"""Isolate production CPU attention; no model or MicroHs required."""
import argparse
import ctypes as C
import os
from pathlib import Path
import random
import statistics
import subprocess
import tempfile
import time

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--heads', type=int, required=True)
p.add_argument('--kv-heads', type=int, required=True)
p.add_argument('--head-dim', type=int, required=True)
p.add_argument('--contexts', type=int, nargs='+', default=[1, 128, 1024])
p.add_argument('--trials', type=int, default=7)
p.add_argument('--iterations', type=int, default=32)
a = p.parse_args()
h, j, d = a.heads, a.kv_heads, a.head_dim
if min(h,j,d,a.trials,a.iterations,*a.contexts) < 1 or h % j:
    p.error('positive dimensions and divisible head geometry required')
root = Path(__file__).resolve().parents[1]
source = (root / 'native/forward_ops.c').read_text()
# Instrument a temporary copy only. The production source remains unchanged.
replacements = [
    ('int64_t width=kv*k;', 'uint64_t tick=now_ns();int64_t width=kv*k;'),
    ('for(int64_t head=0;head<h;head++){', 'phase[0]+=now_ns()-tick;for(int64_t head=0;head<h;head++){tick=now_ns();'),
    ('double total=0;for(int64_t t=0;t<=pos;t++){', 'phase[1]+=now_ns()-tick;tick=now_ns();double total=0;for(int64_t t=0;t<=pos;t++){'),
    ('double acc[k];', 'phase[2]+=now_ns()-tick;tick=now_ns();double acc[k];'),
    ('out[head*k+j] = (float)(acc[j] / total);', 'out[head*k+j] = (float)(acc[j] / total);\n        phase[3]+=now_ns()-tick;'),
]
for old,new in replacements:
    if source.count(old) != 1:
        raise SystemExit('production source changed; inspect instrumentation anchor: '+old)
    source=source.replace(old,new)
source = """#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <time.h>
static uint64_t phase[4];
static uint64_t now_ns(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec*1000000000u+t.tv_nsec;
}
void phase_reset(void) { for(int i=0;i<4;i++) phase[i]=0; }
uint64_t phase_get(int i) { return phase[i]; }
""" + source

with tempfile.TemporaryDirectory() as tmp:
    tmp=Path(tmp)
    instrumented=tmp/'instrumented.c'
    instrumented.write_text(source)
    libs=[]
    for name,src in [('baseline',root/'native/forward_ops.c'),('profile',instrumented)]:
        lib=tmp/(name+'.so')
        subprocess.run([os.environ.get('CC','cc'),'-std=c99','-O3','-ffp-contract=off','-shared','-fPIC','-I'+str(root/'native'),str(src),'-lm','-o',str(lib)],check=True)
        dll=C.CDLL(str(lib))
        dll.mt_fw_attend.argtypes=[C.c_int64]*6+[C.POINTER(C.c_float)]*7
        dll.mt_fw_attend.restype=None
        libs.append(dll)
    baseline,profile=libs
    profile.phase_get.argtypes=[C.c_int]
    profile.phase_get.restype=C.c_uint64
    profile.phase_reset.restype=None
    rng=random.Random(42)
    def buf(n): return (C.c_float*n)(*(rng.uniform(-1,1) for _ in range(n)))
    print(f'heads={h} kv_heads={j} head_dim={d} trials={a.trials} iterations={a.iterations}')
    print('context baseline_us profiled_us append_us qk_us softmax_us av_us overhead_pct')
    for n in a.contexts:
        q,key,v=buf(h*d),buf(j*d),buf(j*d)
        kc,vc=buf(n*j*d),buf(n*j*d)
        scores=(C.c_float*n)()
        out=(C.c_float*(h*d))()
        args=(d,h,j,n,0,n-1,q,key,v,kc,vc,scores,out)
        baseline.mt_fw_attend(*args)
        expected=bytes(out)
        profile.mt_fw_attend(*args)
        if bytes(out)!=expected: raise RuntimeError(f'context {n}: bitwise parity failed')
        samples=[[],[]]; phases=[[] for _ in range(4)]
        for trial in range(a.trials):
            for mode in ([0,1] if trial%2==0 else [1,0]):
                dll=libs[mode]
                if mode: profile.phase_reset()
                start=time.perf_counter_ns()
                for _ in range(a.iterations): dll.mt_fw_attend(*args)
                samples[mode].append((time.perf_counter_ns()-start)/a.iterations/1000)
                if mode:
                    for i in range(4): phases[i].append(profile.phase_get(i)/a.iterations/1000)
        b,t=map(statistics.median,samples)
        print(n,*(f'{x:.3f}' for x in [b,t,*map(statistics.median,phases),100*(t/b-1)]),flush=True)
    print('ATTENTION PROFILE BITWISE: PASS')
