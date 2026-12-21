#!/usr/bin/env python3
"""Isolate production CPU attention; no model or MicroHs required."""
import argparse
import ctypes as C
import os
import math
import platform
import struct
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
p.add_argument('--ordered-neon', action='store_true',
               help='compare baseline with explicit ordered AArch64 NEON QK')
p.add_argument('--parallel-fp64', action='store_true',
               help='compare baseline with parallel FP64 QK')
p.add_argument('--grouped-av', action='store_true',
               help='compare A2 with paired GQA value reduction')
a = p.parse_args()
if a.grouped_av:
    if a.ordered_neon or a.parallel_fp64:
        p.error('choose one candidate')
    a.parallel_fp64 = True
if a.ordered_neon and a.parallel_fp64:
    p.error('choose one candidate')
compare = a.ordered_neon or a.parallel_fp64
if a.ordered_neon and platform.machine().lower() not in ('arm64', 'aarch64'):
    p.error('--ordered-neon requires native AArch64')
h, j, d = a.heads, a.kv_heads, a.head_dim
if min(h,j,d,a.trials,a.iterations,*a.contexts) < 1 or h % j:
    p.error('positive dimensions and divisible head geometry required')
root = Path(__file__).resolve().parents[1]
source = (root / 'native/forward_ops.c').read_text()
# Candidate is experimental: never change the production source on disk.
ordered_neon = r"""
#include <arm_neon.h>
static inline double dot_ordered(int64_t n, const float *q, const float *key)
{
    double sum = 0;
    int64_t j = 0;
    for (; j <= n - 4; j += 4) {
        float32x4_t a = vld1q_f32(q + j);
        float32x4_t b = vld1q_f32(key + j);
        float64x2_t lo = vmulq_f64(vcvt_f64_f32(vget_low_f32(a)),
                                  vcvt_f64_f32(vget_low_f32(b)));
        float64x2_t hi = vmulq_f64(vcvt_high_f64_f32(a),
                                  vcvt_high_f64_f32(b));
        sum += vgetq_lane_f64(lo, 0);
        sum += vgetq_lane_f64(lo, 1);
        sum += vgetq_lane_f64(hi, 0);
        sum += vgetq_lane_f64(hi, 1);
    }
    for (; j < n; ++j) sum += (double)q[j] * key[j];
    return sum;
}
"""
parallel_fp64 = r"""
#if defined(__aarch64__)
#include <arm_neon.h>
#endif
static inline double dot_ordered(int64_t n, const float *q, const float *key)
{
    int64_t j = 0;
    double sum = 0;
#if defined(__aarch64__)
    float64x2_t a = vdupq_n_f64(0), b = a, c = a, d = a;
    for (; j <= n - 8; j += 8) {
        float32x4_t x = vld1q_f32(q+j), y = vld1q_f32(key+j);
        float32x4_t z = vld1q_f32(q+j+4), w = vld1q_f32(key+j+4);
        a = vaddq_f64(a, vmulq_f64(vcvt_f64_f32(vget_low_f32(x)), vcvt_f64_f32(vget_low_f32(y))));
        b = vaddq_f64(b, vmulq_f64(vcvt_high_f64_f32(x), vcvt_high_f64_f32(y)));
        c = vaddq_f64(c, vmulq_f64(vcvt_f64_f32(vget_low_f32(z)), vcvt_f64_f32(vget_low_f32(w))));
        d = vaddq_f64(d, vmulq_f64(vcvt_high_f64_f32(z), vcvt_high_f64_f32(w)));
    }
    sum = vaddvq_f64(vaddq_f64(vaddq_f64(a,b),vaddq_f64(c,d)));
#else
    double acc[8] = {0};
    for (; j <= n - 8; j += 8)
        for (int i=0; i<8; ++i) acc[i] += (double)q[j+i]*key[j+i];
    for (int i=0; i<8; ++i) sum += acc[i];
#endif
    for (; j<n; ++j) sum += (double)q[j]*key[j];
    return sum;
}
"""
original = source
if compare:
    start = source.index('static inline double dot_ordered(')
    end = source.index('void mt_fw_attend(', start)
    source = source[:start] + (parallel_fp64 if a.parallel_fp64 else ordered_neon) + source[end:]
# Pair adjacent query heads within each KV group. Keep the per-head
# reduction order and the public scratch buffer's final-head contents.
grouped = r"""
#include <stdlib.h>
#ifndef TICK
#define TICK() ((void)0)
#define PHASE(i) ((void)0)
#endif
void mt_fw_attend(int64_t k,int64_t h,int64_t kv,int64_t count,int64_t layer,int64_t pos,const float *q,const float *key,const float *v,float *kc,float *vc,float *scores,float *out) {
    TICK();
    int64_t width=kv*k, group=h/kv;
    kc+=layer*count*width; vc+=layer*count*width;
    memcpy(kc+pos*width,key,(size_t)width*sizeof(float));
    memcpy(vc+pos*width,v,(size_t)width*sizeof(float));
    float *extra=group>1 ? malloc((size_t)(pos+1)*sizeof(float)) : NULL;
    if(group>1 && !extra) abort();
    PHASE(0);
    for(int64_t g=0;g<kv;g++) {
        for(int64_t offset=0;offset<group;offset+=2) {
            int64_t head=g*group+offset, pair=offset+1<group;
            float *s[2]={pair?extra:scores,scores};
            double total[2]={0,0};
            for(int b=0;b<=pair;b++) {
                TICK();
                float top=-INFINITY;
                for(int64_t t=0;t<=pos;t++) {
                    double sum=dot_ordered(k,q+(head+b)*k,kc+t*width+g*k);
                    s[b][t]=(float)(sum/sqrt((double)k));
                    if(s[b][t]>top) top=s[b][t];
                }
                PHASE(1); TICK();
                for(int64_t t=0;t<=pos;t++) {
                    s[b][t]=(float)exp((double)(s[b][t]-top));
                    total[b]+=s[b][t];
                }
                PHASE(2);
            }
            TICK();
            double a[k], b[k];
            for(int64_t i=0;i<k;i++) a[i]=b[i]=0;
            if(pair) {
                for(int64_t t=0;t<=pos;t++) {
                    const float *row=vc+t*width+g*k;
                    double x=s[0][t], y=s[1][t];
                    for(int64_t i=0;i<k;i++) {
                        double value=row[i];
                        a[i]+=x*value; b[i]+=y*value;
                    }
                }
            } else {
                for(int64_t t=0;t<=pos;t++) {
                    const float *row=vc+t*width+g*k;
                    double x=s[0][t];
                    for(int64_t i=0;i<k;i++) a[i]+=x*row[i];
                }
            }
            for(int64_t i=0;i<k;i++) {
                out[head*k+i]=(float)(a[i]/total[0]);
                if(pair) out[(head+1)*k+i]=(float)(b[i]/total[1]);
            }
            PHASE(3);
        }
    }
    TICK(); free(extra); PHASE(0);
}
"""
if a.grouped_av:
    original = source  # A2 is the reference, not A0.
    source = source[:source.index('void mt_fw_attend(')] + grouped
candidate = source
# Instrument a temporary copy only. The production source remains unchanged.
replacements = [
    ('int64_t width=kv*k;', 'uint64_t tick=now_ns();int64_t width=kv*k;'),
    ('for(int64_t head=0;head<h;head++){', 'phase[0]+=now_ns()-tick;for(int64_t head=0;head<h;head++){tick=now_ns();'),
    ('double total=0;for(int64_t t=0;t<=pos;t++){', 'phase[1]+=now_ns()-tick;tick=now_ns();double total=0;for(int64_t t=0;t<=pos;t++){'),
    ('double acc[k];', 'phase[2]+=now_ns()-tick;tick=now_ns();double acc[k];'),
    ('out[head*k+j] = (float)(acc[j] / total);', 'out[head*k+j] = (float)(acc[j] / total);\n        phase[3]+=now_ns()-tick;'),
]
for old,new in ([] if a.grouped_av else replacements):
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
if a.grouped_av:
    source = source.replace('#ifndef TICK', '#define TICK() (tick=now_ns())\n#define PHASE(i) (phase[i]+=now_ns()-tick)\n#ifndef TICK')
    source = source.replace('    TICK();\n    int64_t width', '    uint64_t tick; TICK();\n    int64_t width', 1)

with tempfile.TemporaryDirectory() as tmp:
    tmp=Path(tmp)
    instrumented=tmp/'instrumented.c'
    instrumented.write_text(source)
    libs=[]
    sources=[('baseline',root/'native/forward_ops.c'),('profile',instrumented)]
    if compare:
        wrapper = '\ndouble test_dot(int64_t n,const float *q,const float *k) { return dot_ordered(n,q,k); }\n'
        base_src=tmp/'baseline.c'
        base_src.write_text(original+wrapper)
        candidate_src=tmp/'candidate.c'
        candidate_src.write_text(candidate+wrapper)
        sources=[('baseline',base_src),('profile',instrumented),('candidate',candidate_src)]
    for name,src in sources:
        lib=tmp/(name+'.so')
        subprocess.run([os.environ.get('CC','cc'),'-std=c99','-O3','-ffp-contract=off','-DMT_ATTENTION_ORDERED','-shared','-fPIC','-I'+str(root/'native'),str(src),'-lm','-o',str(lib)],check=True)
        dll=C.CDLL(str(lib))
        dll.mt_fw_attend.argtypes=[C.c_int64]*6+[C.POINTER(C.c_float)]*7
        dll.mt_fw_attend.restype=None
        libs.append(dll)
    baseline,profile=libs[:2]
    profile.phase_get.argtypes=[C.c_int]
    profile.phase_get.restype=C.c_uint64
    profile.phase_reset.restype=None
    rng=random.Random(42)
    def buf(n): return (C.c_float*n)(*(rng.uniform(-1,1) for _ in range(n)))
    max_dot_error = 0.0
    if compare:
        for dll in (baseline,libs[2]):
            dll.test_dot.argtypes=[C.c_int64,C.POINTER(C.c_float),C.POINTER(C.c_float)]
            dll.test_dot.restype=C.c_double
        for dim in sorted(set([1,2,3,4,5,7,8,9,31,32,33,63,64,65,127,128,129,d])):
            for _ in range(32):
                x,y=buf(dim),buf(dim)
                ref, got = baseline.test_dot(dim,x,y), libs[2].test_dot(dim,x,y)
                if a.parallel_fp64:
                    exact = math.fsum(float(u)*float(v) for u,v in zip(x,y))
                    bound = 4*dim*2**-53*math.fsum(abs(float(u)*float(v)) for u,v in zip(x,y))
                    max_dot_error = max(max_dot_error, abs(got-exact))
                    if not math.isfinite(got) or abs(got-exact)>bound:
                        raise RuntimeError(f'dot numerical mismatch: dim={dim}')
                elif struct.pack('d',ref) != struct.pack('d',got):
                    raise RuntimeError(f'dot bitwise mismatch: dim={dim}')
        print(f'PARALLEL DOT NUMERICAL: PASS max_abs={max_dot_error:.3g}' if a.parallel_fp64 else 'ORDERED DOT BITWISE: PASS')
    if a.grouped_av: print('baseline=A2 candidate=A3-paired-AV')
    print(f'heads={h} kv_heads={j} head_dim={d} trials={a.trials} iterations={a.iterations}')
    print('context baseline_us profiled_us append_us qk_us softmax_us av_us overhead_pct' + (' candidate_us speedup candidate_profile_overhead_pct' if compare else ''))
    for n in a.contexts:
        q,key,v=buf(h*d),buf(j*d),buf(j*d)
        kc,vc=buf(n*j*d),buf(n*j*d)
        scores=(C.c_float*n)()
        out=(C.c_float*(h*d))()
        args=(d,h,j,n,0,n-1,q,key,v,kc,vc,scores,out)
        baseline.mt_fw_attend(*args)
        expected=(bytes(out),bytes(scores),bytes(kc),bytes(vc))
        reference = list(out), list(scores)
        if compare:
            libs[2].mt_fw_attend(*args)
            candidate_expected = (bytes(out),bytes(scores),bytes(kc),bytes(vc))
        else:
            candidate_expected = expected
        profile.mt_fw_attend(*args)
        if (bytes(out),bytes(scores),bytes(kc),bytes(vc))!=candidate_expected: raise RuntimeError(f'context {n}: instrumentation bitwise parity failed')
        if compare:
            libs[2].mt_fw_attend(*args)
            if a.grouped_av:
                if (bytes(out),bytes(scores),bytes(kc),bytes(vc)) != expected:
                    raise RuntimeError(f'context {n}: grouped AV bitwise mismatch')
                errors = [0,0]
            elif a.parallel_fp64:
                if (bytes(kc),bytes(vc)) != expected[2:]:
                    raise RuntimeError('KV mismatch')
                errors = []
                for ref, got in zip(reference, (out,scores)):
                    diff = [abs(x-y) for x,y in zip(ref,got)]
                    if any(not math.isfinite(y) or e > 2e-6 + 2e-5*abs(x) for x,y,e in zip(ref,got,diff)):
                        raise RuntimeError(f'context {n}: numerical parity failed')
                    errors.append(max(diff))
            elif (bytes(out),bytes(scores),bytes(kc),bytes(vc))!=expected: raise RuntimeError(f'context {n}: candidate bitwise parity failed')
        samples=[[] for _ in libs]; phases=[[] for _ in range(4)]
        for trial in range(a.trials):
            for mode in (([0,2,1] if trial%2==0 else [1,2,0]) if compare else ([0,1] if trial%2==0 else [1,0])):
                dll=libs[mode]
                if mode == 1: profile.phase_reset()
                start=time.perf_counter_ns()
                for _ in range(a.iterations): dll.mt_fw_attend(*args)
                samples[mode].append((time.perf_counter_ns()-start)/a.iterations/1000)
                if mode == 1:
                    for i in range(4): phases[i].append(profile.phase_get(i)/a.iterations/1000)
        b,t=map(statistics.median,samples[:2])
        values=[b,t,*map(statistics.median,phases),100*(t/b-1)]
        if compare:
            c=statistics.median(samples[2])
            values += [c,b/c,100*(t/c-1)]
        print(n,*(f'{x:.3f}' for x in values),flush=True)
        if a.parallel_fp64:
            print(f'  numerical context={n} output_max_abs={errors[0]:.3g} score_max_abs={errors[1]:.3g} paired_speedup_min={min(x/y for x,y in zip(samples[0],samples[2])):.3f} paired_speedup_max={max(x/y for x,y in zip(samples[0],samples[2])):.3f}',flush=True)
    print('ATTENTION PROFILE BITWISE: PASS')
    if a.grouped_av: print('GROUPED AV BITWISE: PASS')
    elif a.parallel_fp64: print('PARALLEL ATTENTION NUMERICAL: PASS')
    elif a.ordered_neon: print('ORDERED ATTENTION BITWISE: PASS')
