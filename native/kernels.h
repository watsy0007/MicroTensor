#include <stdint.h>
void mt_fill(float *,int64_t,float);
void mt_copy(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *);
void mt_fuse(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *,int64_t,float *);
void mt_reduce(float *,const float *,int64_t,int64_t,const int64_t *,const int64_t *,int64_t,int64_t,int64_t);
void mt_matmul(float *,const float *,const float *,int64_t,int64_t,int64_t);
int64_t mt_prefix_scores(float *,const float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t,const int64_t *,const int64_t *);
int64_t mt_prefix_softmax(float *,const float *,const float *,int64_t,int64_t,const int64_t *);
int64_t mt_prefix_values(float *,const float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t,const int64_t *,const int64_t *);

int64_t mt_argmax(const float *,int64_t);
int64_t mt_sample(const float *,int64_t,float,int64_t,float,int64_t,int64_t *);
int64_t mt_batch_attention(float *,const float *,const float *,const float *,float *,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t);
