/* GGUF weight decoding and matrix-vector kernels. Q8_0 stores 32 signed
 * bytes and one little-endian binary16 scale per 34-byte block. */
#ifndef MT_QUANT_Q8_H
#define MT_QUANT_Q8_H
#include <stdint.h>
float mt_fp16_to_f32(uint16_t h);
int mt_q8_dequant(const uint8_t *src, int64_t bytes, float *dst, int64_t count);
int mt_f32_read(const uint8_t *src, int64_t bytes, float *dst, int64_t count);
int mt_q8_matvec(const uint8_t *, int64_t, const float *, int64_t, float *, int64_t);
int mt_f32_matvec(const uint8_t *, int64_t, const float *, int64_t, float *, int64_t);
int mt_matvec_backend(void);
int mt_q8_matvec_scalar(const uint8_t *, int64_t, const float *, int64_t, float *, int64_t);
int mt_f32_matvec_scalar(const uint8_t *, int64_t, const float *, int64_t, float *, int64_t);
int mt_scale_hardware_available(void);
int mt_scale_decode(int, const uint16_t *, float *, int64_t, const float *);
int mt_q8_matvec_scale(int, const uint8_t *, int64_t, const float *, int64_t, float *, int64_t, const float *);
/* Experimental kernels: 0 baseline, 1 rows2, 2 rows4, 3 split accumulators, 4 FP16 intermediate. */
int mt_q8_kernel_available(int mode);
int mt_q8_matvec_kernel(int mode,const uint8_t *w,int64_t bytes,const float *x,int64_t width,float *y,int64_t rows);
#endif
