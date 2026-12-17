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
