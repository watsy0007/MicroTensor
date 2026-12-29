#include <stdint.h>
#ifdef MT_TRAIN_METAL
#include <stdlib.h>
#include <string.h>
#include "metal_training.h"
#include "storage.h"
#endif
#if defined(__aarch64__) && defined(__ARM_NEON)
#include <arm_neon.h>
#endif
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_BACKWARD_GEMM)
/* X^T dY. Both inputs expose eight adjacent values per batch item.
 * Each lane accumulates one result in the original K order. */
static void backward8(float *out, const float *a, const float *b,
                      int64_t k, int64_t n, int64_t ac, int64_t br) {
    float32x4_t lo[8] = {0}, hi[8] = {0};
    for (int64_t t = 0; t < k; ++t) {
        float32x4_t x = vld1q_f32(a + t*ac), y = vld1q_f32(a + t*ac + 4);
        float32x4_t l = vld1q_f32(b + t*br), h = vld1q_f32(b + t*br + 4);
#define ROW(i, v, lane) do { \
        lo[i] = vaddq_f32(lo[i], vmulq_laneq_f32(l, v, lane)); \
        hi[i] = vaddq_f32(hi[i], vmulq_laneq_f32(h, v, lane)); \
    } while (0)
        ROW(0,x,0); ROW(1,x,1); ROW(2,x,2); ROW(3,x,3);
        ROW(4,y,0); ROW(5,y,1); ROW(6,y,2); ROW(7,y,3);
#undef ROW
    }
    for (int i = 0; i < 8; ++i) {
        vst1q_f32(out + i*n, lo[i]);
        vst1q_f32(out + i*n + 4, hi[i]);
    }
}
#endif

void mt_matmul_strided(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
#ifdef MT_TRAIN_METAL
    /* MNIST MLP first-layer gradient, contiguous X and dY only. */
    if (m == 784 && k == mt_training_batch() && n == mt_training_width() && ar == 1 && ac == m && br == n && bc == 1) {
        const char *enabled = getenv("MT_TRAIN_METAL");
        if (enabled && !strcmp(enabled, "1")) {
            mt_metal_mnist_dw(out, a, b);
            return;
        }
    }
#endif
    int64_t rows = 0, cols = 0;
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_BACKWARD_GEMM)
    if (ar == 1 && bc == 1 && k >= 8 && m >= 8 && n >= 8) {
        rows = m - m % 8;
        cols = n - n % 8;
        for (int64_t i = 0; i < rows; i += 8)
            for (int64_t j = 0; j < cols; j += 8)
                backward8(out + i*n + j, a + i, b + j, k, n, ac, br);
    }
#endif
    for(int64_t i = cols == n ? rows : 0; i<m; i++) {
        int64_t j = i < rows ? cols : 0;
#if defined(__aarch64__) && defined(__ARM_NEON)
        if(bc==1) for(;j+4<=n;j+=4) {
            float32x4_t v=vdupq_n_f32(0);
            for(int64_t t=0;t<k;t++) v=vaddq_f32(v,vmulq_n_f32(vld1q_f32(b+t*br+j),a[i*ar+t*ac]));
            vst1q_f32(out+i*n+j,v);
        }
#endif
        for(;j<n;j++) {float acc=0; for(int64_t t=0;t<k;t++) acc+=a[i*ar+t*ac]*b[t*br+j*bc]; out[i*n+j]=acc;}
    }
}
