#include <stdint.h>
#include <stddef.h>
#include <math.h>
/* All descriptors use int64_t, offsets in float elements. */
static int64_t offset(int64_t i, int64_t rank, const int64_t *dims, const int64_t *st) {
    int64_t o=0; for(int64_t d=rank;d-->0;) { o+=(i%dims[d])*st[d]; i/=dims[d]; } return o;
}
/* Match the existing postfix IR once per invocation, not per element.
 * Specialize contiguous and scalar leaves and rank-2 row bias. */
#ifndef MT_DISABLE_FUSION374
static int fast_fuse(float *out,const float *const *slots,int64_t n,int64_t w,const int64_t *dims,const int64_t *code,int64_t count) {
    #define OP(j) code[(j)*w]
    #define ID(j) code[(j)*w+1]
#ifndef MT_DISABLE_TRAIN_FUSION
    if (count == 3 && OP(0) == 9 && OP(1) == 1 && OP(2) == 2) {
        const float *x = slots[ID(0)];
        for (int64_t i = 0; i < n; ++i) out[i] = expf(-x[i]);
        return 1;
    }
    if (count == 3 && OP(0) == 10 && OP(1) == 9 && OP(2) == 5 && n > 0) {
        const float scalar = slots[ID(0)][0], *x = slots[ID(1)];
        for (int64_t i = 0; i < n; ++i) out[i] = scalar + x[i];
        return 1;
    }
    if (count == 3 && w == 4 && OP(0) == 9 && OP(1) == 0 && OP(2) == 5
        && code[w+2] == 0 && code[w+3] == 1 && dims[1] > 0 && n % dims[1] == 0) {
        const float *x = slots[ID(0)], *bias = slots[ID(1)];
        const int64_t cols = dims[1];
        for (int64_t i = 0; i < n; i += cols)
            for (int64_t j = 0; j < cols; ++j) out[i+j] = x[i+j] + bias[j];
        return 1;
    }
    // SiLU backward. Preserve both divisions and both negations in the IR.
    if (count == 11 && OP(0) == 9 && OP(1) == 9 && OP(2) == 8
        && OP(3) == 9 && OP(4) == 9 && ID(1) == ID(4) && OP(5) == 8
        && OP(6) == 1 && OP(7) == 9 && OP(8) == 7 && OP(9) == 1 && OP(10) == 5) {
        const float *up = slots[ID(0)], *den = slots[ID(1)];
        const float *prod = slots[ID(3)], *e = slots[ID(7)];
        for (int64_t i = 0; i < n; ++i)
            out[i] = up[i] / den[i] + (-((-(prod[i] / den[i])) * e[i]));
        return 1;
    }
#else
    (void)dims;
#endif
    if ((count==7 || count==9) && OP(0)==9 && OP(1)==10 && OP(2)==9 && ID(0)==ID(2)
        && OP(3)==1 && OP(4)==2 && OP(5)==5 && OP(6)==8
        && (count==7 || (OP(7)==9 && OP(8)==7))) {
        const float *x=slots[ID(0)]; float one=slots[ID(1)][0];
        if(count==7) for(int64_t i=0;i<n;i++) out[i]=x[i]/(one+expf(-x[i]));
        else { const float *up=slots[ID(7)];
            for(int64_t i=0;i<n;i++) { float gate=x[i]/(one+expf(-x[i])); out[i]=gate*up[i]; }
        }
        return 1;
    }
    if(count==3 && OP(0)==9 && OP(1)==9) {
        const float *a=slots[ID(0)],*b=slots[ID(1)];
        switch(OP(2)) {
        case 5: for(int64_t i=0;i<n;i++) out[i]=a[i]+b[i]; return 1;
        case 6: for(int64_t i=0;i<n;i++) out[i]=a[i]-b[i]; return 1;
        case 7: for(int64_t i=0;i<n;i++) out[i]=a[i]*b[i]; return 1;
        case 8: for(int64_t i=0;i<n;i++) out[i]=a[i]/b[i]; return 1;
        }
    }
    #undef OP
    #undef ID
    return 0;
}
#endif
void mt_fuse_slots(float *out,const float *const *slots,int64_t n,int64_t rank,const int64_t *dims,const int64_t *code,int64_t count,float *stack) {
    int64_t width=rank+2;
#ifndef MT_DISABLE_FUSION374
    if(fast_fuse(out,slots,n,width,dims,code,count)) return;
#endif
    for(int64_t i=0;i<n;i++) { int64_t sp=0;
        for(int64_t j=0;j<count;j++) { const int64_t *p=code+j*width; float b;
            switch(p[0]) {
            case 0: stack[sp++]=slots[p[1]][offset(i,rank,dims,p+2)]; break;
            case 9: stack[sp++]=slots[p[1]][i]; break;
            case 10: stack[sp++]=slots[p[1]][0]; break;
            case 1: stack[sp-1]=-stack[sp-1]; break;
            case 2: stack[sp-1]=expf(stack[sp-1]); break;
            case 3: stack[sp-1]=logf(stack[sp-1]); break;
            case 4: stack[sp-1]=sqrtf(stack[sp-1]); break;
            case 5: b=stack[--sp]; stack[sp-1]+=b; break;
            case 6: b=stack[--sp]; stack[sp-1]-=b; break;
            case 7: b=stack[--sp]; stack[sp-1]*=b; break;
            case 8: b=stack[--sp]; stack[sp-1]/=b; break;
            }
        } out[i]=stack[0];
    }
}

#include "session.h"
#include <stdlib.h>
#include <string.h>
#if defined(MT_TRAIN_METAL) || defined(MT_TRAIN_LM)
#include "metal_training.h"
#endif
#if defined(__aarch64__) && defined(__ARM_NEON)
#include <arm_neon.h>
#endif
/* Four rows share each weight load. No packing or heap workspace.
 * Keep the original GEMV for short K and remaining rows. */
#ifndef MT_GEMM_MIN_K
#define MT_GEMM_MIN_K 64
#endif
#ifndef MT_DISABLE_GEMM4
/* 4x2 register tile: reuse four activation vectors across two outputs.
 * Keep independent accumulators and the original K reduction order. */
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_GEMM42)
static void mt_gemm42(float *out,const float *a,const float *b,int64_t k,int64_t n,int64_t ar,int64_t bc) {
    const float *a0=a,*a1=a+ar,*a2=a+2*ar,*a3=a+3*ar;
    const float *w0=b,*w1=b+bc;
    float32x4_t z=vdupq_n_f32(0);
    float32x4_t x0=z,x1=z,x2=z,x3=z,y0=z,y1=z,y2=z,y3=z;
    int64_t t=0;
    for(;k-t>=4;t+=4) {
        float32x4_t u=vld1q_f32(w0+t),v=vld1q_f32(w1+t);
        float32x4_t r0=vld1q_f32(a0+t),r1=vld1q_f32(a1+t);
        float32x4_t r2=vld1q_f32(a2+t),r3=vld1q_f32(a3+t);
        x0=vaddq_f32(x0,vmulq_f32(r0,u)); y0=vaddq_f32(y0,vmulq_f32(r0,v));
        x1=vaddq_f32(x1,vmulq_f32(r1,u)); y1=vaddq_f32(y1,vmulq_f32(r1,v));
        x2=vaddq_f32(x2,vmulq_f32(r2,u)); y2=vaddq_f32(y2,vmulq_f32(r2,v));
        x3=vaddq_f32(x3,vmulq_f32(r3,u)); y3=vaddq_f32(y3,vmulq_f32(r3,v));
    }
    float s0=vaddvq_f32(x0),s1=vaddvq_f32(x1),s2=vaddvq_f32(x2),s3=vaddvq_f32(x3);
    float q0=vaddvq_f32(y0),q1=vaddvq_f32(y1),q2=vaddvq_f32(y2),q3=vaddvq_f32(y3);
    for(;t<k;t++) {
        float u=w0[t],v=w1[t];
        s0+=a0[t]*u; q0+=a0[t]*v;
        s1+=a1[t]*u; q1+=a1[t]*v;
        s2+=a2[t]*u; q2+=a2[t]*v;
        s3+=a3[t]*u; q3+=a3[t]*v;
    }
    out[0]=s0; out[1]=q0; out[n]=s1; out[n+1]=q1;
    out[2*n]=s2; out[2*n+1]=q2; out[3*n]=s3; out[3*n+1]=q3;
}
#endif
static void mt_gemm4(float *out,const float *a,const float *b,int64_t k,int64_t n,int64_t ar,int64_t bc) {
    const float *a0=a,*a1=a+ar,*a2=a+2*ar,*a3=a+3*ar;
    int64_t j=0;
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_GEMM42)
    for(;n-j>=2;j+=2) mt_gemm42(out+j,a,b+j*bc,k,n,ar,bc);
#endif
    for(;j<n;j++) {
        const float *w=b+j*bc;
        float s0=0,s1=0,s2=0,s3=0;
        int64_t t=0;
#if defined(__aarch64__) && defined(__ARM_NEON)
        float32x4_t v0=vdupq_n_f32(0),v1=v0,v2=v0,v3=v0;
        for(;k-t>=4;t+=4) {
            float32x4_t v=vld1q_f32(w+t);
            v0=vaddq_f32(v0,vmulq_f32(vld1q_f32(a0+t),v));
            v1=vaddq_f32(v1,vmulq_f32(vld1q_f32(a1+t),v));
            v2=vaddq_f32(v2,vmulq_f32(vld1q_f32(a2+t),v));
            v3=vaddq_f32(v3,vmulq_f32(vld1q_f32(a3+t),v));
        }
        s0=vaddvq_f32(v0); s1=vaddvq_f32(v1);
        s2=vaddvq_f32(v2); s3=vaddvq_f32(v3);
#endif
        for(;t<k;t++) {
            float v=w[t];
            s0+=a0[t]*v; s1+=a1[t]*v;
            s2+=a2[t]*v; s3+=a3[t]*v;
        }
        out[j]=s0; out[n+j]=s1; out[2*n+j]=s2; out[3*n+j]=s3;
    }
}
#endif
int mt_storage_gemm4_available(int64_t m,int64_t k) {
#ifdef MT_DISABLE_GEMM4
    (void)m; (void)k; return 0;
#else
    return m>=4 && k>=MT_GEMM_MIN_K;
#endif
}
// TrainMNIST selects one specialization at startup, before preparing any
// sessions or compiling the process-wide Metal pipelines.
static int batch = 100, width = 128;
int64_t mt_training_batch(void) { return batch; }
int64_t mt_training_width(void) { return width; }
int64_t mt_training_shape(int64_t b, int64_t h) {
    static int configured;
    if (configured || (b != 50 && b != 100 && b != 200) ||
        (h != 128 && h != 256 && h != 512)) return 0;
    batch = (int)b;
    width = (int)h;
    configured = 1;
    return 1;
}

static void matmul_single(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
#ifdef MT_TRAIN_METAL
    if (m == batch && k == 784 && n == width && ar == k && ac == 1 && br == 1 && bc == k) {
        const char *metal = getenv("MT_TRAIN_METAL"), *forward = getenv("MT_TRAIN_FORWARD");
        if (metal && !strcmp(metal, "1") && forward && !strcmp(forward, "1")) {
            mt_metal_mnist_forward(out, a, b);
            return;
        }
    }
#endif
    if(m>0 && ac==1 && br==1) {
        int64_t i=0;
#ifndef MT_DISABLE_GEMM4
        if(mt_storage_gemm4_available(m,k)) {
            for(;m-i>=4;i+=4) mt_gemm4(out+i*n,a+i*ar,b,k,n,ar,bc);
        }
#endif
        for(;i<m;i++) {
        const float *row=a+i*ar;
        for(int64_t j=0;j<n;j++) {
            const float *w=b+j*bc; int64_t t=0; float sum=0;
#if defined(__aarch64__) && defined(__ARM_NEON)
            float32x4_t v=vdupq_n_f32(0);
            for(;t+4<=k;t+=4) v=vaddq_f32(v,vmulq_f32(vld1q_f32(row+t),vld1q_f32(w+t)));
            sum=vaddvq_f32(v);
#endif
            for(;t<k;t++) sum+=row[t]*w[t];
            out[i*n+j]=sum;
        }
        }
    } else mt_matmul_strided(out,a,b,m,k,n,ar,ac,br,bc);
}

void mt_matmul13(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
#ifdef MT_TRAIN_LM
    int64_t dims[] = {m,n}, sa[] = {ar,ac}, sb[] = {br,bc};
    if (mt_lm_try_matmul(out,a,b,2,k,dims,sa,sb)) return;
#endif
    matmul_single(out,a,b,m,k,n,ar,ac,br,bc);
}

// Leading batch axes may have independent strides after a head permutation.
void mt_batch_matmul(float *out, const float *a, const float *b, int64_t batches,
                     int64_t rank, int64_t k, const int64_t *dims,
                     const int64_t *sa, const int64_t *sb) {
#ifdef MT_TRAIN_LM
    if (mt_lm_try_matmul(out,a,b,rank,k,dims,sa,sb)) return;
#endif
    const int64_t r = rank-2, m = dims[r], n = dims[r+1];
    for (int64_t i = 0; i < batches; ++i)
        matmul_single(out+i*m*n, a+offset(i,r,dims,sa), b+offset(i,r,dims,sb),
                    m,k,n,sa[r],sa[r+1],sb[r],sb[r+1]);
}

#ifndef MT_TRAIN_METAL
#include "training_ops.h"
// Exercise the grouped schedule and bank-specific bindings on CPU.
void mt_training_matmul_group(float *const *table, const int64_t *code, int64_t count) {
    for (int64_t i = 0; i < count; ++i) {
        int64_t rank = code[4];
        float *out = table[code[1]], *a = table[code[2]], *b = table[code[3]];
        if (code[0] == 0) {
            const int64_t *dims = code+6;
            int64_t batches = 1;
            for (int64_t j = 0; j < rank-2; ++j) batches *= dims[j];
            mt_batch_matmul(out,a,b,batches,rank,code[5],dims,dims+rank,dims+2*rank);
        } else {
            MTTrainingOp d;
            if (!mt_training_op_shape(&d,code)) abort();
            if (mt_training_fused(code[0])) {
                MTTrainingOp right;
                if (!mt_training_right_product(code)) abort();
                code += 6+3*rank;
                if (!mt_training_op_shape(&right,code)) abort();
                const float *x = table[code[2]], *y = table[code[3]];
                for (uint32_t j = 0; j < d.count; ++j)
                    out[j] = mt_training_op_value(a,b,&d,j) + mt_training_op_value(x,y,&right,j);
            } else {
                for (uint32_t j = 0; j < d.count; ++j) out[j] = mt_training_op_value(a,b,&d,j);
            }
        }
        code += 6+3*rank;
    }
}
#endif

// Gather table rows or accumulate their adjoints in logical token order.
int64_t mt_embedding(float *out, const float *src, const float *ids,
                     int64_t rows, int64_t width, int64_t count, int64_t rs,
                     int64_t cs, int64_t is, int64_t scatter) {
    if (scatter)
        for (int64_t j = 0; j < rows*width; ++j) out[j] = 0;
    for (int64_t i = 0; i < count; ++i) {
        float x = ids[i*is];
        if (!(x >= 0 && x < rows) || x != truncf(x)) return 0;
        int64_t row = (int64_t)x;
        if (scatter) {
            for (int64_t j = 0; j < width; ++j)
                out[row*width+j] += src[i*rs+j*cs];
        } else {
            for (int64_t j = 0; j < width; ++j)
                out[i*width+j] = src[row*rs+j*cs];
        }
    }
    return 1;
}

int64_t mt_all_finite(const float *xs, int64_t n) {
    int64_t i = 0;
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_FINITE_NEON)
    // Shift out the sign. An all-ones exponent sorts above every finite FP32.
    if (n >= 16) {
        uint32x4_t a = vdupq_n_u32(0), b = a, c = a, d = a;
        for (; i <= n - 16; i += 16) {
            a = vmaxq_u32(a, vshlq_n_u32(vreinterpretq_u32_f32(vld1q_f32(xs+i)), 1));
            b = vmaxq_u32(b, vshlq_n_u32(vreinterpretq_u32_f32(vld1q_f32(xs+i+4)), 1));
            c = vmaxq_u32(c, vshlq_n_u32(vreinterpretq_u32_f32(vld1q_f32(xs+i+8)), 1));
            d = vmaxq_u32(d, vshlq_n_u32(vreinterpretq_u32_f32(vld1q_f32(xs+i+12)), 1));
        }
        if (vmaxvq_u32(vmaxq_u32(vmaxq_u32(a,b), vmaxq_u32(c,d))) >= UINT32_C(0xff000000))
            return 0;
    }
#endif
    for (; i < n; ++i)
        if (!isfinite(xs[i])) return 0;
    return 1;
}

// Keep the expression tree's FP32 operation order. Compile with contraction
// disabled, as for the reference interpreter above.
void mt_moment(float *out, int64_t n, const float *beta, const float *old,
               const float *alpha, const float *grad, int64_t cols,
               int64_t rs, int64_t cs, int64_t square) {
    const float b = *beta, a = *alpha;
    for (int64_t row = 0; row < n / cols; ++row) {
        const float *g = grad + row * rs;
        for (int64_t j = 0; j < cols; ++j) {
            int64_t i = row * cols + j;
            float x = g[j * cs];
            out[i] = b * old[i] + a * (square ? x*x : x);
        }
    }
}

void mt_adaptive(float *out, int64_t n, const float *w, const float *lr,
                 const float *m, const float *a, const float *v, const float *b,
                 const float *eps, const float *one, const float *wd) {
    const float rate = *lr, ca = *a, cb = *b, e = *eps;
    const float scale = wd ? *one - rate * *wd : 1.0f;
    for (int64_t i = 0; i < n; ++i) {
        float direction = (m[i] / ca) / (sqrtf(v[i] / cb) + e);
        out[i] = (wd ? w[i] * scale : w[i]) - rate * direction;
    }
}

#if defined(__aarch64__) && defined(__ARM_NEON)
static inline void adam4(float *out, float *m, float *v, const float *w,
                         const float *old_m, const float *old_v, float32x4_t x,
                         float ca, float cb, float b1, float u1, float b2, float u2,
                         float lr, float eps, float wd, float scale) {
    float32x4_t mi = vaddq_f32(vmulq_n_f32(vld1q_f32(old_m), b1),
                               vmulq_n_f32(x, u1));
    float32x4_t vi = vaddq_f32(vmulq_n_f32(vld1q_f32(old_v), b2),
                               vmulq_n_f32(vmulq_f32(x,x), u2));
    float32x4_t denom = vaddq_f32(vsqrtq_f32(vdivq_f32(vi, vdupq_n_f32(cb))),
                                  vdupq_n_f32(eps));
    float32x4_t direction = vdivq_f32(vdivq_f32(mi, vdupq_n_f32(ca)), denom);
    float32x4_t base = vld1q_f32(w);
    if (wd) base = vmulq_n_f32(base, scale);
    vst1q_f32(m, mi);
    vst1q_f32(v, vi);
    vst1q_f32(out, vsubq_f32(base, vmulq_n_f32(direction, lr)));
}
#endif

// Direct outputs are distinct from each other and all inputs. The gradient
// may be a transpose. Keep the same FP32 operations as the separate loops.
void mt_adam_step(float *restrict out, float *restrict m, float *restrict v,
                  const float *w, const float *old_m, const float *old_v,
                  const float *grad, const float *a, const float *b,
                  int64_t n, int64_t cols, int64_t rs, int64_t cs,
                  float b1, float u1, float b2, float u2,
                  float lr, float eps, float wd) {
    const float ca = *a, cb = *b, scale = 1.0f - lr * wd;
    int64_t row = 0;
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_ADAM_TRANSPOSE)
    // Read four adjacent rows of a transposed gradient per load.
    if (rs == 1 && cs >= 4 && cols % 4 == 0 && cols > 0) {
        for (; row + 4 <= n / cols; row += 4) {
            for (int64_t j = 0; j < cols; j += 4) {
                const float *p = grad + row + j * cs;
                float32x4x2_t lo = vtrnq_f32(vld1q_f32(p), vld1q_f32(p+cs));
                float32x4x2_t hi = vtrnq_f32(vld1q_f32(p+2*cs), vld1q_f32(p+3*cs));
                float32x4_t x[4] = {
                    vcombine_f32(vget_low_f32(lo.val[0]), vget_low_f32(hi.val[0])),
                    vcombine_f32(vget_low_f32(lo.val[1]), vget_low_f32(hi.val[1])),
                    vcombine_f32(vget_high_f32(lo.val[0]), vget_high_f32(hi.val[0])),
                    vcombine_f32(vget_high_f32(lo.val[1]), vget_high_f32(hi.val[1]))
                };
                for (int r = 0; r < 4; ++r) {
                    int64_t i = (row+r)*cols + j;
                    adam4(out+i, m+i, v+i, w+i, old_m+i, old_v+i, x[r],
                          ca, cb, b1, u1, b2, u2, lr, eps, wd, scale);
                }
            }
        }
    }
#endif
    for (; row < n / cols; ++row) {
        const float *g = grad + row * rs;
        int64_t j = 0;
#if defined(__aarch64__) && defined(__ARM_NEON)
        for (; cols - j >= 4; j += 4) {
            int64_t i = row * cols + j;
            const float *p = g + j * cs;
            float32x4_t x = cs == 1 ? vld1q_f32(p)
                : (float32x4_t){p[0], p[cs], p[2*cs], p[3*cs]};
            adam4(out+i, m+i, v+i, w+i, old_m+i, old_v+i, x,
                  ca, cb, b1, u1, b2, u2, lr, eps, wd, scale);
        }
#endif
        for (; j < cols; ++j) {
            int64_t i = row * cols + j;
            float x = g[j * cs];
            float mi = b1 * old_m[i] + u1 * x;
            float vi = b2 * old_v[i] + u2 * (x * x);
            float direction = (mi / ca) / (sqrtf(vi / cb) + eps);
            m[i] = mi;
            v[i] = vi;
            out[i] = (wd ? w[i] * scale : w[i]) - lr * direction;
        }
    }
}

int64_t mt_training_mlp_enabled(void) {
#ifdef MT_TRAIN_METAL
    const char *metal = getenv("MT_TRAIN_METAL"), *forward = getenv("MT_TRAIN_FORWARD");
    if (!metal || strcmp(metal, "1") || !forward || strcmp(forward, "1")) return 0;
#endif
    const char *mode = getenv("MT_TRAIN_FULL_FORWARD");
    return mode && (!strcmp(mode, "1") || !strcmp(mode, "strict"));
}

// Match the CPU plan's expf, addition and division for both the activation
// and the two intermediates consumed by the SiLU gradient.
void mt_training_silu(float *h, const float *b1, float *e, float *d) {
    for (int i = 0; i < batch*width; ++i) {
        float z = h[i] + b1[i%width];
        e[i] = expf(-z);
        d[i] = 1.0f + e[i];
        h[i] = z / d[i];
    }
}

#ifndef MT_TRAIN_METAL
// Exercise the same prepared command and arena aliases on CPU-only hosts.
void mt_training_mlp(const float *x, const float *w1, const float *b1,
                     const float *w2, const float *b2, float *h, float *m,
                     float *e, float *d, float *y) {
    mt_matmul13(h, x, w1, batch,784,width, 784,1,1,784);
    mt_training_silu(h, b1, e, d);
    mt_matmul13(m, h, w2, batch,width,10, width,1,1,width);
    for (int i = 0; i < batch*10; ++i) y[i] = m[i] + b2[i%10];
}
#endif

int64_t mt_training_backward_enabled(void) {
#ifdef MT_TRAIN_METAL
    const char *mlp = getenv("MT_TRAIN_FULL_FORWARD");
    const char *table = getenv("MT_TRAIN_SILU_TABLE"), *logs = getenv("MT_TRAIN_LOG_TABLE");
    if (!mlp || strcmp(mlp,"1") || !table || !*table || !logs || !*logs) return 0;
#endif
    const char *mode = getenv("MT_TRAIN_BACKWARD");
    return mode && !strcmp(mode, "1");
}

#ifndef MT_TRAIN_METAL
// CPU oracle for the same destructive schedule as the Metal encoders.
// Keep the two divisions in the SiLU adjoint and the dense-label CE gradient.
void mt_training_backward(const float *x, const float *w2, const float *target,
                          const float *e, const float *den, float *h, float *y,
                          float *rows, float *loss, float *dw1, float *db1, float *dw2, float *db2) {
    float total = 0;
    for (int r = 0; r < batch; ++r) {
        float *z = y + r*10;
        const float *t = target + r*10;
        float mx = -INFINITY, sum = 0, ex[10], scale = 0, value = 0;
        for (int j = 0; j < 10; ++j) if (mx <= z[j]) mx = z[j];
        for (int j = 0; j < 10; ++j) {
            z[j] -= mx;
            ex[j] = expf(z[j]);
            sum += ex[j];
        }
        for (int j = 0; j < 10; ++j) {
            value += t[j] * (z[j] - logf(sum));
            z[j] = (-1.0f/(float)batch)*t[j];
            scale += -z[j];
        }
        for (int j = 0; j < 10; ++j) z[j] += (scale/sum)*ex[j];
        rows[r] = value;
        total += value;
    }
    *loss = -(total/(float)batch);
    mt_matmul_strided(dw2,h,y,width,batch,10,1,width,10,1);
    for (int j = 0; j < 10; ++j) {
        float sum = 0;
        for (int r = 0; r < batch; ++r) sum += y[r*10+j];
        db2[j] = sum;
    }
    for (int i = 0; i < batch*width; ++i) {
        float u = 0;
        for (int j = 0; j < 10; ++j) u += y[i/width*10+j]*w2[j*width+i%width];
        h[i] = u/den[i] + (-((-(u*h[i]/den[i])) * e[i]));
    }
    for (int j = 0; j < width; ++j) {
        float sum = 0;
        for (int r = 0; r < batch; ++r) sum += h[r*width+j];
        db1[j] = sum;
    }
    mt_matmul_strided(dw1,x,h,784,batch,width,1,784,width,1);
}
#endif

int64_t mt_training_optimizer_enabled(void) {
    const char *mode = getenv("MT_TRAIN_OPTIMIZER");
    return mode && !strcmp(mode, "1");
}

#ifndef MT_TRAIN_METAL
// The table contains two banks [weights, corrections, m, v], loss and
// four physical gradients. Both matrix gradients are transposed views.
int64_t mt_training_optimizer(float *const *p, float lr, float b1, float b2, float eps, float wd) {
    const int size[] = {width*784,width,10*width,10}, cols[] = {784,width,width,10};
    float *const *dst = p+14;
    float u1 = 1.0f-b1, u2 = 1.0f-b2;
    *dst[4] = b1 * *p[4] + u1;
    *dst[5] = b2 * *p[5] + u2;
    int valid = isfinite(*p[28]) && isfinite(*dst[4]) && isfinite(*dst[5]);
    for (int i=0; i<4; ++i) {
        int rows = size[i]/cols[i];
        mt_adam_step(dst[i],dst[6+i],dst[10+i],p[i],p[6+i],p[10+i],p[29+i],
                     dst[4],dst[5],size[i],cols[i],1,rows,b1,u1,b2,u2,lr,eps,wd);
        valid &= mt_all_finite(dst[i],size[i]) && mt_all_finite(dst[6+i],size[i])
                 && mt_all_finite(dst[10+i],size[i]);
    }
    return valid;
}
#endif

int64_t mt_training_single_enabled(void) {
    const char *mode = getenv("MT_TRAIN_SINGLE");
    return mode && !strcmp(mode, "1");
}

#ifndef MT_TRAIN_METAL
// The single-step table extends the optimizer table with
// input, target, hidden, projection, exponential, denominator and logits.
int64_t mt_training_step(float *const *p, float lr, float b1, float b2, float eps, float wd) {
    mt_training_mlp(p[33],p[0],p[1],p[2],p[3],p[35],p[36],p[37],p[38],p[39]);
    mt_training_backward(p[33],p[2],p[34],p[37],p[38],p[35],p[39],p[36],
                         p[28],p[29],p[30],p[31],p[32]);
    return mt_training_optimizer(p,lr,b1,b2,eps,wd);
}
#endif
