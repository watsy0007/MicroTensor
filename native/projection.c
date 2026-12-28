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

/* Packed Q8_0 weights and FP32 activations. Share each block across up
 * to four rows, keeping the scalar GEMV block accumulation order. */
int mt_project_q8(const float *x, const uint8_t *w, float *y, int64_t bytes,
                  int64_t m, int64_t k, int64_t n) {
    const int64_t limit = PTRDIFF_MAX / sizeof(float);
    if (!x || !w || !y || m<=0 || k<=0 || n<=0 || k%32 ||
        m>limit/k || m>limit/n || n>limit/k || bytes!=n*(k/32)*34 ||
        overlaps(y,m*n,x,m*k)) return -1;
    uintptr_t u=(uintptr_t)y, v=(uintptr_t)w;
    if (u<=v ? v-u < m*n*sizeof(float) : u-v < (uintptr_t)bytes) return -1;
    if (m==1) return mt_q8_matvec(w,bytes,x,k,y,n);
    for (int64_t i=0; i<m; i+=4) {
        int count = m-i<4 ? (int)(m-i) : 4;
        for (int64_t j=0; j<n; ++j) {
            float sums[4]={0};
            const uint8_t *p=w+j*(k/32)*34;
            for (int64_t b=0; b<k; b+=32, p+=34) {
                float d=mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1]<<8)));
                float dots[4]={0};
                for (int a=0; a<32; ++a) {
                    int q=p[2+a];
                    float f=(float)(q<128 ? q : q-256);
                    for (int r=0; r<count; ++r) dots[r]+=f*x[(i+r)*k+b+a];
                }
                for (int r=0; r<count; ++r) sums[r]+=d*dots[r];
            }
            for (int r=0; r<count; ++r) y[(i+r)*n+j]=sums[r];
        }
    }
    return 0;
}
