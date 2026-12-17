#include "activation_q8.h"
#include <math.h>
#include <stddef.h>
#include <string.h>
#if defined(__aarch64__) && defined(__ARM_FEATURE_DOTPROD) && !defined(MT_FORCE_SCALAR)
#include <arm_neon.h>
#define MT_DOT 1
#else
#define MT_DOT 0
#endif
int mt_activation_sdot_available(void) { return MT_DOT; }
static int valid_width(int64_t n) { return n>0 && n%32==0 && (uint64_t)n<=SIZE_MAX/sizeof(float); }
int mt_activation_quantize(const float *x,int64_t n,int8_t *q,float *d) {
    if (!x || !q || !d || !valid_width(n)) return -1;
    for (int64_t i=0;i<n;++i) if (!isfinite(x[i])) return -1;
    for (int64_t b=0;b<n/32;++b) {
        float m=0;
        for(int j=0;j<32;++j) m=fmaxf(m,fabsf(x[b*32+j]));
        float s=m/127.0f;
        if (m!=0 && s==0) s=m; /* preserve tiny subnormal blocks */
        d[b]=s;
        for(int j=0;j<32;++j) {
            float v=s==0?0:roundf(x[b*32+j]/s);
            q[b*32+j]=(int8_t)fmaxf(-127,fminf(127,v));
        }
    }
    return 0;
}
static inline float scale(uint16_t h) {
    unsigned e=(h>>10)&31u,m=h&1023u; uint32_t u;
    if(e==0 && m) { unsigned k=0; while(!(m&1024u)){m<<=1;++k;} u=((113u-k)<<23)|((m&1023u)<<13); }
    else if(e==0) u=0;
    else if(e==31) u=0x7f800000u|(m<<13)|(m?0x400000u:0);
    else u=((e+112u)<<23)|(m<<13);
    u|=(uint32_t)(h&0x8000u)<<16; float f; memcpy(&f,&u,4); return f;
}
static inline int32_t dot_scalar(const uint8_t *w,const int8_t *x) {
    int32_t s=0; for(int j=0;j<32;++j) s+=(w[j]<128?(int)w[j]:(int)w[j]-256)*(int)x[j]; return s;
}
#if MT_DOT
static inline int32_t dot_neon(const uint8_t *w,const int8_t *x) {
    int32x4_t a=vdupq_n_s32(0);
    a=vdotq_s32(a,vreinterpretq_s8_u8(vld1q_u8(w)),vld1q_s8(x));
    a=vdotq_s32(a,vreinterpretq_s8_u8(vld1q_u8(w+16)),vld1q_s8(x+16));
    return vaddvq_s32(a);
}
#endif
int mt_activation_matvec(int mode,const uint8_t *w,int64_t bytes,const int8_t *q,const float *d,int64_t n,float *y,int64_t rows) {
    if(!w||!q||!d||!y||!valid_width(n)||rows<=0||bytes<=0||mode<0||mode>MT_DOT) return -1;
    int64_t rb=n/32*34;
    if(bytes%rb||bytes/rb!=rows||(uint64_t)bytes>SIZE_MAX||(uint64_t)rows>SIZE_MAX/sizeof(float)) return -1;
    for(int64_t r=0;r<rows;++r) {
        float sum=0;
        for(int64_t b=0;b<n/32;++b) {
            const uint8_t *p=w+r*rb+b*34;
            int32_t v;
#if MT_DOT
            if(mode==1) v=dot_neon(p+2,q+b*32); else
#endif
            v=dot_scalar(p+2,q+b*32);
            sum+=scale((uint16_t)(p[0]|((unsigned)p[1]<<8)))*d[b]*(float)v;
        }
        y[r]=sum;
    }
    return 0;
}

#if MT_DOT
static inline float32x4_t block_vec(const uint8_t *p,const int8_t *q,float dx,int hw) {
    int32x4_t a=vdupq_n_s32(0);
    a=vdotq_s32(a,vreinterpretq_s8_u8(vld1q_u8(p+2)),vld1q_s8(q));
    a=vdotq_s32(a,vreinterpretq_s8_u8(vld1q_u8(p+18)),vld1q_s8(q+16));
    uint16_t h=(uint16_t)(p[0]|((unsigned)p[1]<<8));
    float dw;
#if defined(__ARM_FP) && (__ARM_FP & 2)
    if(hw) { __fp16 v; memcpy(&v,&h,2); dw=(float)v; } else
#else
    (void)hw;
#endif
    dw=scale(h);
    return vmulq_n_f32(vcvtq_f32_s32(a),dw*dx);
}
#define DEFINE_VEC(NAME,K,HW) \
static void NAME(const uint8_t *w,const int8_t *q,const float *d,int64_t nb,float *y,int64_t rows) { \
    for(int64_t r=0;r<rows;++r) { \
        float32x4_t acc[K]; for(int j=0;j<K;++j) acc[j]=vdupq_n_f32(0); \
        int64_t b=0; const uint8_t *p=w+r*nb*34; \
        for(;b+K<=nb;b+=K) for(int j=0;j<K;++j) \
            acc[j]=vaddq_f32(acc[j],block_vec(p+(b+j)*34,q+(b+j)*32,d[b+j],HW)); \
        for(;b<nb;++b) acc[0]=vaddq_f32(acc[0],block_vec(p+b*34,q+b*32,d[b],HW)); \
        for(int j=1;j<K;++j) acc[0]=vaddq_f32(acc[0],acc[j]); \
        y[r]=vaddvq_f32(acc[0]); \
    } \
}
DEFINE_VEC(vec1,1,0)
DEFINE_VEC(vec2,2,0)
DEFINE_VEC(vec4,4,0)
#if defined(__ARM_FP) && (__ARM_FP & 2)
DEFINE_VEC(vec_hw,2,1)
#endif
#endif
int mt_activation_kernel_available(int mode) {
    if(mode==0) return 1;
    if(mode>=1 && mode<=4) return MT_DOT;
#if MT_DOT && defined(__ARM_FP) && (__ARM_FP & 2)
    if(mode==5) return 1;
#endif
    return 0;
}
int mt_activation_matvec_kernel(int mode,const uint8_t *w,int64_t bytes,const int8_t *q,const float *d,int64_t n,float *y,int64_t rows) {
    if(!mt_activation_kernel_available(mode)) return -1;
    if(mode<=1) return mt_activation_matvec(mode,w,bytes,q,d,n,y,rows);
    if(!w||!q||!d||!y||!valid_width(n)||rows<=0||bytes<=0) return -1;
    int64_t rb=n/32*34;
    if(bytes%rb||bytes/rb!=rows||(uint64_t)bytes>SIZE_MAX||(uint64_t)rows>SIZE_MAX/sizeof(float)) return -1;
#if MT_DOT
    switch(mode) {
    case 2: vec1(w,q,d,n/32,y,rows); return 0;
    case 3: vec2(w,q,d,n/32,y,rows); return 0;
    case 4: vec4(w,q,d,n/32,y,rows); return 0;
#if defined(__ARM_FP) && (__ARM_FP & 2)
    case 5: vec_hw(w,q,d,n/32,y,rows); return 0;
#endif
    }
#endif
    return -1;
}
/* Read-only streaming checksum; unsigned arithmetic is modulo 2^64. */
uint64_t mt_activation_stream(const uint8_t *p,int64_t n) {
    if(!p||n<=0||(uint64_t)n>SIZE_MAX) return 0;
    uint64_t a=0,b=0,c=0,d=0; int64_t i=0;
    for(;i<=n-32;i+=32) { uint64_t v[4]; memcpy(v,p+i,32); a+=v[0]; b+=v[1]; c+=v[2]; d+=v[3]; }
    for(;i<n;++i) a+=p[i];
    return a+b+c+d;
}
