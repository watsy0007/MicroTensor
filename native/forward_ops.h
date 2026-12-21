/* Native transformer operators. Norm, gate and RoPE update activations in place.
 * Attention appends K/V at pos and attends over the inclusive prefix [0,pos]. */
#ifndef MT_FORWARD_OPS_H
#define MT_FORWARD_OPS_H
#include <stdint.h>
void mt_fw_copy(int64_t n,const float *a,float *b);
void mt_fw_add(int64_t n,const float *a,float *b);
void mt_fw_norm(int64_t n,int64_t heads,double eps,const float *w,float *x);
void mt_fw_gate(int64_t n,float *g,const float *u);
void mt_fw_rope(int64_t n,int64_t heads,int64_t pos,double theta,int64_t neox,float *x);
void mt_fw_attend(int64_t k,int64_t h,int64_t kv,int64_t count,int64_t layer,int64_t pos,const float *q,const float *key,const float *v,float *kc,float *vc,float *scores,float *out);
#endif
