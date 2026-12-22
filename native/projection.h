#ifndef MT_PROJECTION_H
#define MT_PROJECTION_H
#include <stdint.h>

/* Dense FP32 X[m,k], W[n,k], Y[m,n]. Caller owns full buffers.
 * AUTO is experimental. No bias, activation, allocation or physical transpose. */
enum mt_projection { MT_PROJ_GEMV, MT_PROJ_STORAGE, MT_PROJ_AUTO };
int mt_project_f32(enum mt_projection mode, const float *x, const float *w,
                   float *y, int64_t m, int64_t k, int64_t n);
#endif
