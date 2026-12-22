/* ISA-specific translation unit: call only after runtime feature check. */
#include <arm_neon.h>
#include <stdint.h>
#include <string.h>
static float scale(const uint8_t *p) {
    uint16_t h=(uint16_t)(p[0]|((unsigned)p[1]<<8));
    __fp16 f; memcpy(&f,&h,2); return (float)f;
}
int mt_dual_sdot_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const int8_t *q2,const float *d2,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t acc=vdupq_n_f32(0);
        for(int64_t b=0;b<n/32;++b,w+=34) {
            int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            acc=vfmaq_n_f32(acc,vcvtq_f32_s32(a),s*d[b]);
            acc=vfmaq_n_f32(acc,vcvtq_f32_s32(c),s*d2[b]);
        } y[r]=vaddvq_f32(acc);
    } return 0;
}
int mt_outlier_sdot_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const uint8_t *idx,const float *v,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t acc=vdupq_n_f32(0); float correction=0;
        for(int64_t b=0;b<n/32;++b,w+=34) {
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),vld1q_s8((const int8_t*)w+2),vld1q_s8(q+b*32));
            a=vdotq_s32(a,vld1q_s8((const int8_t*)w+18),vld1q_s8(q+b*32+16));
            float s=scale(w);
            acc=vfmaq_n_f32(acc,vcvtq_f32_s32(a),s*d[b]);
            if(idx[b]!=255) { unsigned z=w[2+idx[b]]; correction+=s*v[b]*(z<128?(int)z:(int)z-256); }
        } y[r]=vaddvq_f32(acc)+correction;
    } return 0;
}

int mt_dual_opt1_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const int8_t *q2,const float *d2,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t a0[1], a1[1];
        for(int j=0;j<1;++j) a0[j]=a1[j]=vdupq_n_f32(0);
        for(int64_t b=0;b<n/32;++b,w+=34) {
            int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[b%1]=vfmaq_n_f32(a0[b%1],vcvtq_f32_s32(a),s*d[b]);
            a1[b%1]=vfmaq_n_f32(a1[b%1],vcvtq_f32_s32(c),s*d2[b]);
        } float32x4_t acc=vdupq_n_f32(0);
        for(int j=0;j<1;++j) acc=vaddq_f32(acc,vaddq_f32(a0[j],a1[j]));
        y[r]=vaddvq_f32(acc);
    } return 0;
}

int mt_dual_opt2_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const int8_t *q2,const float *d2,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t a0[2], a1[2];
        for(int j=0;j<2;++j) a0[j]=a1[j]=vdupq_n_f32(0);
        int64_t base=0;
        for(;base+2<=n/32;base+=2) {
{ int64_t b=base+0;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[0]=vfmaq_n_f32(a0[0],vcvtq_f32_s32(a),s*d[b]);
            a1[0]=vfmaq_n_f32(a1[0],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
{ int64_t b=base+1;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[1]=vfmaq_n_f32(a0[1],vcvtq_f32_s32(a),s*d[b]);
            a1[1]=vfmaq_n_f32(a1[1],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
}
 for(int64_t b=base;b<n/32;++b,w+=34) {
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[0]=vfmaq_n_f32(a0[0],vcvtq_f32_s32(a),s*d[b]);
            a1[0]=vfmaq_n_f32(a1[0],vcvtq_f32_s32(c),s*d2[b]);
} float32x4_t acc=vdupq_n_f32(0);
        for(int j=0;j<2;++j) acc=vaddq_f32(acc,vaddq_f32(a0[j],a1[j]));
        y[r]=vaddvq_f32(acc);
    } return 0;
}

int mt_dual_opt4_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const int8_t *q2,const float *d2,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t a0[4], a1[4];
        for(int j=0;j<4;++j) a0[j]=a1[j]=vdupq_n_f32(0);
        int64_t base=0;
        for(;base+4<=n/32;base+=4) {
{ int64_t b=base+0;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[0]=vfmaq_n_f32(a0[0],vcvtq_f32_s32(a),s*d[b]);
            a1[0]=vfmaq_n_f32(a1[0],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
{ int64_t b=base+1;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[1]=vfmaq_n_f32(a0[1],vcvtq_f32_s32(a),s*d[b]);
            a1[1]=vfmaq_n_f32(a1[1],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
{ int64_t b=base+2;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[2]=vfmaq_n_f32(a0[2],vcvtq_f32_s32(a),s*d[b]);
            a1[2]=vfmaq_n_f32(a1[2],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
{ int64_t b=base+3;
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[3]=vfmaq_n_f32(a0[3],vcvtq_f32_s32(a),s*d[b]);
            a1[3]=vfmaq_n_f32(a1[3],vcvtq_f32_s32(c),s*d2[b]);
 w+=34; }
}
 for(int64_t b=base;b<n/32;++b,w+=34) {
int8x16_t w0=vld1q_s8((const int8_t*)w+2),w1=vld1q_s8((const int8_t*)w+18);
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q+b*32));
            int32x4_t c=vdotq_s32(vdupq_n_s32(0),w0,vld1q_s8(q2+b*32));
            a=vdotq_s32(a,w1,vld1q_s8(q+b*32+16));
            c=vdotq_s32(c,w1,vld1q_s8(q2+b*32+16));
            float s=scale(w);
            a0[0]=vfmaq_n_f32(a0[0],vcvtq_f32_s32(a),s*d[b]);
            a1[0]=vfmaq_n_f32(a1[0],vcvtq_f32_s32(c),s*d2[b]);
} float32x4_t acc=vdupq_n_f32(0);
        for(int j=0;j<4;++j) acc=vaddq_f32(acc,vaddq_f32(a0[j],a1[j]));
        y[r]=vaddvq_f32(acc);
    } return 0;
}

int mt_outlier_branchless_impl(const uint8_t *w,int64_t n,const int8_t *q,const float *d,const uint8_t *idx,const float *v,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t acc=vdupq_n_f32(0); float correction=0;
        for(int64_t b=0;b<n/32;++b,w+=34) {
            int32x4_t a=vdotq_s32(vdupq_n_s32(0),vld1q_s8((const int8_t*)w+2),vld1q_s8(q+b*32));
            a=vdotq_s32(a,vld1q_s8((const int8_t*)w+18),vld1q_s8(q+b*32+16));
            float s=scale(w);
            acc=vfmaq_n_f32(acc,vcvtq_f32_s32(a),s*d[b]);
            unsigned j=idx[b]&31u;
            int z=((const int8_t*)w)[2+j];
            correction+=s*v[b]*(float)z;
        } y[r]=vaddvq_f32(acc)+correction;
    } return 0;
}

#ifdef MT_BENCH_DUAL_PAIR
#include "dual_pair.inc"
#endif
