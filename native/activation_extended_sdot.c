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
