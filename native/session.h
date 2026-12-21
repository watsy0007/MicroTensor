/* Strided rank-2 matrix multiplication: A[m,k] times B[k,n] into contiguous
 * output[m,n]. Input row and column strides are in float elements. */
#include <stdint.h>
void mt_matmul_strided(float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t);
