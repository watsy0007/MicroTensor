#include <stdint.h>
#include <stddef.h>
#include <math.h>
/* All descriptors use int64_t, offsets in float elements. */
static int64_t offset(int64_t i, int64_t rank, const int64_t *dims, const int64_t *st) {
    int64_t o=0; for(int64_t d=rank;d-->0;) { o+=(i%dims[d])*st[d]; i/=dims[d]; } return o;
}
/* Match the existing postfix IR once per invocation, not per element.
 * Only contiguous/scalar leaves are specialized; all other layouts fall back. */
#ifndef MT_DISABLE_FUSION374
static int fast_fuse(float *out,const float *const *slots,int64_t n,int64_t w,const int64_t *code,int64_t count) {
    #define OP(j) code[(j)*w]
    #define ID(j) code[(j)*w+1]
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
    if(fast_fuse(out,slots,n,width,code,count)) return;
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
void mt_matmul13(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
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

int64_t mt_all_finite(const float *xs, int64_t n) {
    for (int64_t i = 0; i < n; ++i)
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

// Direct outputs are distinct from each other and all inputs. The gradient
// may be a transpose. Keep the same FP32 operations as the separate loops.
void mt_adam_step(float *restrict out, float *restrict m, float *restrict v,
                  const float *w, const float *old_m, const float *old_v,
                  const float *grad, const float *a, const float *b,
                  int64_t n, int64_t cols, int64_t rs, int64_t cs,
                  float b1, float u1, float b2, float u2,
                  float lr, float eps, float wd) {
    const float ca = *a, cb = *b, scale = 1.0f - lr * wd;
    for (int64_t row = 0; row < n / cols; ++row) {
        const float *g = grad + row * rs;
        int64_t j = 0;
#if defined(__aarch64__) && defined(__ARM_NEON)
        for (; cols - j >= 4; j += 4) {
            int64_t i = row * cols + j;
            const float *p = g + j * cs;
            float32x4_t x = cs == 1 ? vld1q_f32(p)
                : (float32x4_t){p[0], p[cs], p[2*cs], p[3*cs]};
            float32x4_t mi = vaddq_f32(vmulq_n_f32(vld1q_f32(old_m+i), b1),
                                       vmulq_n_f32(x, u1));
            float32x4_t vi = vaddq_f32(vmulq_n_f32(vld1q_f32(old_v+i), b2),
                                       vmulq_n_f32(vmulq_f32(x,x), u2));
            float32x4_t denom = vaddq_f32(vsqrtq_f32(vdivq_f32(vi, vdupq_n_f32(cb))),
                                          vdupq_n_f32(eps));
            float32x4_t direction = vdivq_f32(vdivq_f32(mi, vdupq_n_f32(ca)), denom);
            float32x4_t base = vld1q_f32(w+i);
            if (wd) base = vmulq_n_f32(base, scale);
            vst1q_f32(m+i, mi);
            vst1q_f32(v+i, vi);
            vst1q_f32(out+i, vsubq_f32(base, vmulq_n_f32(direction, lr)));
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
