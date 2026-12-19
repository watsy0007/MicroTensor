#ifndef MT_METAL_ATTENTION_H
#define MT_METAL_ATTENTION_H
#include "metal_runtime.h"
typedef struct MTMetalKV MTMetalKV;
MTMetalKV *mt_metal_kv_create(MTMetal *, unsigned capacity, unsigned heads, unsigned dim);
void mt_metal_kv_free(MTMetalKV *);
void mt_metal_kv_reset(MTMetalKV *);
unsigned mt_metal_kv_length(const MTMetalKV *);
int mt_metal_kv_append(MTMetal *, MTMetalKV *, MTMetalBuffer *k, MTMetalBuffer *v);
int mt_metal_attention(MTMetal *, MTMetalKV *, MTMetalBuffer *q, MTMetalBuffer *out, unsigned heads, unsigned repeats);
#endif
