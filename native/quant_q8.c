#include "quant_q8.h"
#include <math.h>
#include <stddef.h>
#if defined(__aarch64__) && defined(__ARM_NEON) && defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__ && !defined(MT_FORCE_SCALAR)
#include <arm_neon.h>
#define MT_NEON 1
#else
#define MT_NEON 0
#endif
float mt_fp16_to_f32(uint16_t h) {
    unsigned e = (h >> 10) & 31u, m = h & 1023u;
    float x;
    if (e == 0) x = ldexpf((float)m, -24);
    else if (e == 31) x = m ? NAN : INFINITY;
    else x = ldexpf((float)(1024u + m), (int)e - 25);
    return (h & 0x8000u) ? -x : x;
}
/* Experimental scale backends. Keep the public reference codec unchanged. */
#include <string.h>
#include <float.h>
_Static_assert(FLT_RADIX == 2 && FLT_MANT_DIG == 24 && FLT_MAX_EXP == 128, "binary32 required");
static inline float scale_bits(uint16_t h) {
    uint32_t e=(h>>10)&31u, m=h&1023u, u;
    if (e==0 && m) {
        unsigned shift=0;
        while (!(m&1024u)) { m<<=1; ++shift; }
        u=((113u-shift)<<23)|((m&1023u)<<13);
    } else if (e==0) u=0;
    else if (e==31) u=0x7f800000u|(m<<13)|(m?0x400000u:0);
    else u=((e+112u)<<23)|(m<<13);
    u|=(uint32_t)(h&0x8000u)<<16;
    float f; memcpy(&f,&u,4); return f;
}
#if MT_NEON && defined(__ARM_FP) && (__ARM_FP & 2)
#define MT_HALF_HW 1
static inline float scale_hw(uint16_t h) {
    __fp16 v; memcpy(&v,&h,2); return (float)v;
}
#else
#define MT_HALF_HW 0
#endif
int mt_scale_hardware_available(void) { return MT_HALF_HW; }
int mt_scale_decode(int mode, const uint16_t *src, float *dst, int64_t n, const float *lut) {
    if (!src || !dst || n<=0 || (uint64_t)n>SIZE_MAX/4) return -1;
    switch(mode) {
    case 0: for(int64_t i=0;i<n;++i) dst[i]=mt_fp16_to_f32(src[i]); break;
    case 1: for(int64_t i=0;i<n;++i) dst[i]=scale_bits(src[i]); break;
#if MT_HALF_HW
    case 2: for(int64_t i=0;i<n;++i) dst[i]=scale_hw(src[i]); break;
#endif
    case 3: if(!lut) return -1; for(int64_t i=0;i<n;++i) dst[i]=lut[src[i]]; break;
    default: return -1;
    } return 0;
}
/* Caller owns non-overlapping buffers of the declared sizes. */
int mt_q8_dequant(const uint8_t *src, int64_t bytes, float *dst, int64_t count) {
    if (count < 0 || bytes < 0 || count % 32 || bytes % 34 || bytes / 34 != count / 32) return -1;
    if (count == 0) return 0;
    if (!src || !dst || (uint64_t)count > SIZE_MAX / sizeof(float) || (uint64_t)bytes > SIZE_MAX) return -1;
    for (int64_t b = 0; b < count / 32; ++b) {
        const uint8_t *p = src + b * 34;
        float d = mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1] << 8)));
        for (int j = 0; j < 32; ++j) {
            int q = p[2+j];
            dst[b*32+j] = d * (float)(q < 128 ? q : q - 256);
        }
    }
    return 0;
}

#include <string.h>
_Static_assert(sizeof(float) == 4, "requires binary32 float");
/* Decode little-endian binary32 without alignment or aliasing assumptions. */
int mt_f32_read(const uint8_t *src, int64_t bytes, float *dst, int64_t count) {
    if (count < 0 || bytes < 0 || bytes % 4 || bytes / 4 != count) return -1;
    if (!count) return 0;
    if (!src || !dst || (uint64_t)bytes > SIZE_MAX) return -1;
    for (int64_t i = 0; i < count; ++i) {
        const uint8_t *p = src + i*4;
        uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1]<<8) |
                     ((uint32_t)p[2]<<16) | ((uint32_t)p[3]<<24);
        memcpy(dst+i, &u, 4);
    }
    return 0;
}

/* x has width elements; y has rows elements. Buffers must not overlap.
 * Validate all dimensions before touching output. */
static int valid_matvec(const uint8_t *w, int64_t bytes, const float *x,
                        int64_t width, float *y, int64_t rows, int64_t rb) {
    return w && x && y && x != y && width > 0 && rows > 0 && rb > 0 &&
        bytes > 0 && bytes % rb == 0 && bytes / rb == rows &&
        (uint64_t)bytes <= SIZE_MAX && (uint64_t)width <= SIZE_MAX / sizeof(float) &&
        (uint64_t)rows <= SIZE_MAX / sizeof(float);
}
int mt_q8_matvec_scalar(const uint8_t *w, int64_t bytes, const float *x,
                 int64_t width, float *y, int64_t rows) {
    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t b = 0; b < width / 32; ++b) {
            const uint8_t *p = w + r * rb + b * 34;
            float d = mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1] << 8)));
            float dot = 0;
            for (int j = 0; j < 32; ++j) {
                int q = p[2+j];
                dot += (float)(q < 128 ? q : q-256) * x[b*32+j];
            }
            sum += d * dot;
        }
        y[r] = sum;
    }
    return 0;
}
int mt_f32_matvec_scalar(const uint8_t *w, int64_t bytes, const float *x,
                  int64_t width, float *y, int64_t rows) {
    if (width <= 0 || width > INT64_MAX / 4) return -1;
    int64_t rb = width * 4;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t j = 0; j < width; ++j) {
            const uint8_t *p = w + r*rb + j*4;
            uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1]<<8) |
                         ((uint32_t)p[2]<<16) | ((uint32_t)p[3]<<24);
            float v;
            memcpy(&v, &u, 4);
            sum += v * x[j];
        }
        y[r] = sum;
    }
    return 0;
}

int mt_matvec_backend(void) { return MT_NEON; }
#if MT_NEON
static inline float32x4_t accumulate4(float32x4_t a, int32x4_t q, const float *x) {
    return vfmaq_f32(a, vcvtq_f32_s32(q), vld1q_f32(x));
}
static inline float32x4_t dot16(int8x16_t q, const float *x) {
    int16x8_t lo = vmovl_s8(vget_low_s8(q));
    int16x8_t hi = vmovl_s8(vget_high_s8(q));
    float32x4_t z = vdupq_n_f32(0);
    float32x4_t a = accumulate4(z, vmovl_s16(vget_low_s16(lo)), x);
    float32x4_t b = accumulate4(z, vmovl_s16(vget_high_s16(lo)), x+4);
    a = accumulate4(a, vmovl_s16(vget_low_s16(hi)), x+8);
    b = accumulate4(b, vmovl_s16(vget_high_s16(hi)), x+12);
    return vaddq_f32(a,b);
}
#endif
static int matvec_portable(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows) {
#if MT_NEON
    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r=0; r<rows; ++r) {
        float32x4_t a = vdupq_n_f32(0), c = a;
        for (int64_t b=0; b<width/32; ++b) {
            const uint8_t *p = w+r*rb+b*34;
            float d = mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
            a = vfmaq_n_f32(a, dot16(vld1q_s8((const int8_t *)(p+2)), x+b*32), d);
            c = vfmaq_n_f32(c, dot16(vld1q_s8((const int8_t *)(p+18)), x+b*32+16), d);
        }
        y[r] = vaddvq_f32(vaddq_f32(a,c));
    }
    return 0;
#else
    return mt_q8_matvec_scalar(w,bytes,x,width,y,rows);
#endif
}
static int matvec_bits(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows) {
#if MT_NEON

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r=0; r<rows; ++r) {
        float32x4_t a = vdupq_n_f32(0), c = a;
        for (int64_t b=0; b<width/32; ++b) {
            const uint8_t *p = w+r*rb+b*34;
            float d = scale_bits((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
            a = vfmaq_n_f32(a, dot16(vld1q_s8((const int8_t *)(p+2)), x+b*32), d);
            c = vfmaq_n_f32(c, dot16(vld1q_s8((const int8_t *)(p+18)), x+b*32+16), d);
        }
        y[r] = vaddvq_f32(vaddq_f32(a,c));
    }
    return 0;
#else

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t b = 0; b < width / 32; ++b) {
            const uint8_t *p = w + r * rb + b * 34;
            float d = scale_bits((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
            float dot = 0;
            for (int j = 0; j < 32; ++j) {
                int q = p[2+j];
                dot += (float)(q < 128 ? q : q-256) * x[b*32+j];
            }
            sum += d * dot;
        }
        y[r] = sum;
    }
    return 0;
#endif
}
 #if MT_HALF_HW
static int matvec_hw(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows) {
#if MT_NEON

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r=0; r<rows; ++r) {
        float32x4_t a = vdupq_n_f32(0), c = a;
        for (int64_t b=0; b<width/32; ++b) {
            const uint8_t *p = w+r*rb+b*34;
            float d = scale_hw((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
            a = vfmaq_n_f32(a, dot16(vld1q_s8((const int8_t *)(p+2)), x+b*32), d);
            c = vfmaq_n_f32(c, dot16(vld1q_s8((const int8_t *)(p+18)), x+b*32+16), d);
        }
        y[r] = vaddvq_f32(vaddq_f32(a,c));
    }
    return 0;
#else

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t b = 0; b < width / 32; ++b) {
            const uint8_t *p = w + r * rb + b * 34;
            float d = scale_hw((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
            float dot = 0;
            for (int j = 0; j < 32; ++j) {
                int q = p[2+j];
                dot += (float)(q < 128 ? q : q-256) * x[b*32+j];
            }
            sum += d * dot;
        }
        y[r] = sum;
    }
    return 0;
#endif
}
#endif
static int matvec_lut(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows, const float *lut) {
#if MT_NEON

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r=0; r<rows; ++r) {
        float32x4_t a = vdupq_n_f32(0), c = a;
        for (int64_t b=0; b<width/32; ++b) {
            const uint8_t *p = w+r*rb+b*34;
            float d = lut[(uint16_t)(p[0] | ((unsigned)p[1]<<8))];
            a = vfmaq_n_f32(a, dot16(vld1q_s8((const int8_t *)(p+2)), x+b*32), d);
            c = vfmaq_n_f32(c, dot16(vld1q_s8((const int8_t *)(p+18)), x+b*32+16), d);
        }
        y[r] = vaddvq_f32(vaddq_f32(a,c));
    }
    return 0;
#else

    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t b = 0; b < width / 32; ++b) {
            const uint8_t *p = w + r * rb + b * 34;
            float d = lut[(uint16_t)(p[0] | ((unsigned)p[1]<<8))];
            float dot = 0;
            for (int j = 0; j < 32; ++j) {
                int q = p[2+j];
                dot += (float)(q < 128 ? q : q-256) * x[b*32+j];
            }
            sum += d * dot;
        }
        y[r] = sum;
    }
    return 0;
#endif
}
int mt_q8_matvec_scale(int mode, const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows, const float *lut) {
    switch(mode) {
    case 0: return matvec_portable(w,bytes,x,width,y,rows);
    case 1: return matvec_bits(w,bytes,x,width,y,rows);
#if MT_HALF_HW
    case 2: return matvec_hw(w,bytes,x,width,y,rows);
#endif
    case 3: return lut ? matvec_lut(w,bytes,x,width,y,rows,lut) : -1;
    default: return -1;
    }
}
int mt_f32_matvec(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows) {
#if MT_NEON
    if (width <= 0 || width > INT64_MAX / 4) return -1;
    int64_t rb = width*4;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r=0; r<rows; ++r) {
        const uint8_t *p = w+r*rb;
        float32x4_t a=vdupq_n_f32(0), b=a;
        int64_t j=0;
        for (; j<=width-8; j+=8) {
            float32x4_t u,v;
            memcpy(&u,p+j*4,16); memcpy(&v,p+j*4+16,16);
            a=vfmaq_f32(a,u,vld1q_f32(x+j));
            b=vfmaq_f32(b,v,vld1q_f32(x+j+4));
        }
        float sum=vaddvq_f32(vaddq_f32(a,b));
        for (;j<width;++j) { float v; memcpy(&v,p+j*4,4); sum+=v*x[j]; }
        y[r]=sum;
    }
    return 0;
#else
    return mt_f32_matvec_scalar(w,bytes,x,width,y,rows);
#endif
}

/* Production uses the measured bitwise baseline on every platform. */
int mt_q8_matvec(const uint8_t *w, int64_t bytes, const float *x, int64_t width, float *y, int64_t rows) {
    return matvec_bits(w,bytes,x,width,y,rows);
}
#if MT_NEON
static inline void block_pair(const uint8_t *p, const float32x4_t *v, float32x4_t *a, float32x4_t *c) {
    float d=scale_bits((uint16_t)(p[0]|((unsigned)p[1]<<8)));
    for(int k=0;k<2;++k) {
        int8x16_t q=vld1q_s8((const int8_t *)(p+2+16*k));
        int16x8_t lo=vmovl_s8(vget_low_s8(q)), hi=vmovl_s8(vget_high_s8(q));
        float32x4_t u=vmulq_f32(vcvtq_f32_s32(vmovl_s16(vget_low_s16(lo))),v[k*4]);
        float32x4_t t=vmulq_f32(vcvtq_f32_s32(vmovl_s16(vget_high_s16(lo))),v[k*4+1]);
        u=vfmaq_f32(u,vcvtq_f32_s32(vmovl_s16(vget_low_s16(hi))),v[k*4+2]);
        t=vfmaq_f32(t,vcvtq_f32_s32(vmovl_s16(vget_high_s16(hi))),v[k*4+3]);
        if(k==0) *a=vfmaq_n_f32(*a,vaddq_f32(u,t),d);
        else *c=vfmaq_n_f32(*c,vaddq_f32(u,t),d);
    }
}
#define ROW_KERNEL(N) \
static int rows##N(const uint8_t *w,int64_t rb,const float *x,int64_t width,float *y,int64_t rows) { \
    int64_t r=0; \
    for(;r<=rows-N;r+=N) { \
        float32x4_t a[N],c[N]; \
        for(int k=0;k<N;++k) a[k]=c[k]=vdupq_n_f32(0); \
        for(int64_t b=0;b<width/32;++b) { \
            float32x4_t v[8]; \
            for(int j=0;j<8;++j) v[j]=vld1q_f32(x+b*32+j*4); \
            for(int k=0;k<N;++k) block_pair(w+(r+k)*rb+b*34,v,&a[k],&c[k]); \
        } \
        for(int k=0;k<N;++k) y[r+k]=vaddvq_f32(vaddq_f32(a[k],c[k])); \
    } \
    return r==rows?0:matvec_bits(w+r*rb,(rows-r)*rb,x,width,y+r,rows-r); \
}
ROW_KERNEL(2)
ROW_KERNEL(4)
static int unroll2(const uint8_t *w,int64_t rb,const float *x,int64_t width,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t a[2]={vdupq_n_f32(0),vdupq_n_f32(0)}, c[2]={a[0],a[1]};
        for(int64_t b=0;b<width/32;++b) {
            const uint8_t *p=w+r*rb+b*34; float d=scale_bits((uint16_t)(p[0]|((unsigned)p[1]<<8)));
            int k=(int)(b&1);
            a[k]=vfmaq_n_f32(a[k],dot16(vld1q_s8((const int8_t *)(p+2)),x+b*32),d);
            c[k]=vfmaq_n_f32(c[k],dot16(vld1q_s8((const int8_t *)(p+18)),x+b*32+16),d);
        }
        y[r]=vaddvq_f32(vaddq_f32(vaddq_f32(a[0],c[0]),vaddq_f32(a[1],c[1])));
    } return 0;
}
#endif
#if MT_NEON && defined(__ARM_FEATURE_FP16_VECTOR_ARITHMETIC)
#define MT_HALF_VECTOR 1
static inline float32x4_t dot16_half(int8x16_t q,const float *x) {
    float16x8_t l=vcvtq_f16_s16(vmovl_s8(vget_low_s8(q))), h=vcvtq_f16_s16(vmovl_s8(vget_high_s8(q)));
    float32x4_t a=vmulq_f32(vcvt_f32_f16(vget_low_f16(l)),vld1q_f32(x));
    float32x4_t b=vmulq_f32(vcvt_f32_f16(vget_high_f16(l)),vld1q_f32(x+4));
    a=vfmaq_f32(a,vcvt_f32_f16(vget_low_f16(h)),vld1q_f32(x+8));
    b=vfmaq_f32(b,vcvt_f32_f16(vget_high_f16(h)),vld1q_f32(x+12));
    return vaddq_f32(a,b);
}
static int halfvec(const uint8_t *w,int64_t rb,const float *x,int64_t width,float *y,int64_t rows) {
    for(int64_t r=0;r<rows;++r) {
        float32x4_t a=vdupq_n_f32(0),c=a;
        for(int64_t b=0;b<width/32;++b) {
            const uint8_t *p=w+r*rb+b*34; float d=scale_bits((uint16_t)(p[0]|((unsigned)p[1]<<8)));
            a=vfmaq_n_f32(a,dot16_half(vld1q_s8((const int8_t *)(p+2)),x+b*32),d);
            c=vfmaq_n_f32(c,dot16_half(vld1q_s8((const int8_t *)(p+18)),x+b*32+16),d);
        } y[r]=vaddvq_f32(vaddq_f32(a,c));
    } return 0;
}
#else
#define MT_HALF_VECTOR 0
#endif
int mt_q8_kernel_available(int mode) {
    return mode==0 || (MT_NEON && mode>=1 && mode<=3) || (MT_HALF_VECTOR && mode==4);
}
int mt_q8_matvec_kernel(int mode,const uint8_t *w,int64_t bytes,const float *x,int64_t width,float *y,int64_t rows) {
    if(!mt_q8_kernel_available(mode) || width<=0 || width%32 || width/32>INT64_MAX/34) return -1;
    int64_t rb=width/32*34;
    if(!valid_matvec(w,bytes,x,width,y,rows,rb)) return -1;
    switch(mode) {
    case 0: return matvec_bits(w,bytes,x,width,y,rows);
#if MT_NEON
    case 1: return rows2(w,rb,x,width,y,rows);
    case 2: return rows4(w,rb,x,width,y,rows);
    case 3: return unroll2(w,rb,x,width,y,rows);
#endif
#if MT_HALF_VECTOR
    case 4: return halfvec(w,rb,x,width,y,rows);
#endif
    default: return -1;
    }
}
