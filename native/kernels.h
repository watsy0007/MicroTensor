#include <stdint.h>
void mt_fill(float *,int64_t,float);
void mt_copy(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *);
void mt_fuse(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *,int64_t,float *);
void mt_reduce(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *,int64_t,int64_t,int64_t);
void mt_matmul(float *,const float *,const float *,int64_t,int64_t,int64_t);
