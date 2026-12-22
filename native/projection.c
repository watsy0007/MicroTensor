#include "projection.h"
#include "storage.h"
#include "quant_q8.h"
#include <stddef.h>

static int overlaps(const void *a, int64_t as, const void *b, int64_t bs) {
    uintptr_t u = (uintptr_t)a, v = (uintptr_t)b;
    return u <= v ? v-u < as*sizeof(float) : u-v < bs*sizeof(float);
}

int mt_project_f32(enum mt_projection mode, const float *x, const float *w,
                   float *y, int64_t m, int64_t k, int64_t n) {
    const int64_t limit = PTRDIFF_MAX / sizeof(float);
    if (!x || !w || !y || m<=0 || k<=0 || n<=0 ||
        m>limit/k || n>limit/k || m>limit/n ||
        overlaps(y,m*n,x,m*k) || overlaps(y,m*n,w,n*k)) return -1;
    if (mode == MT_PROJ_AUTO)
        mode = mt_storage_gemm4_available(m,k) ? MT_PROJ_STORAGE : MT_PROJ_GEMV;
    if (mode == MT_PROJ_STORAGE) {
        mt_matmul13(y,x,w,m,k,n,k,1,1,k);
        return 0;
    }
    if (mode != MT_PROJ_GEMV) return -1;
    for (int64_t i=0; i<m; ++i)
        if (mt_f32_matvec((const uint8_t *)w,n*k*sizeof(float),x+i*k,k,y+i*n,n))
            return -1;
    return 0;
}
