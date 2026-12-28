#ifndef MT_PROJECTION_H
#define MT_PROJECTION_H
#include <stdint.h>

/* Dense FP32 X[m,k], W[n,k], Y[m,n]. Caller owns full buffers.
 * AUTO is experimental. No bias, activation, allocation or physical transpose. */
enum mt_projection { MT_PROJ_GEMV, MT_PROJ_STORAGE, MT_PROJ_AUTO };
int mt_project_f32(enum mt_projection mode, const float *x, const float *w,
                   float *y, int64_t m, int64_t k, int64_t n);
/* GGUF borrow may point at an unaligned byte range. Check before casting. */
static inline int mt_ffn_f32(int tiled, const float *x, const uint8_t *w,
                             float *y, int64_t m, int64_t k, int64_t n) {
    if ((uintptr_t)w % sizeof(float)) return -1;
    return mt_project_f32(tiled ? MT_PROJ_STORAGE : MT_PROJ_GEMV,
                          x, (const float *)w, y, m, k, n);
}
int mt_project_q8(const float *x, const uint8_t *w, float *y, int64_t bytes,
                  int64_t m, int64_t k, int64_t n);
#endif
