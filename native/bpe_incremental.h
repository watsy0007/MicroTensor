#ifndef MT_BPE_INCREMENTAL_H
#define MT_BPE_INCREMENTAL_H
#include <stdint.h>
void *mt_bpe_open(void *, const int64_t *, int64_t);
void mt_bpe_close(void *);
int64_t mt_bpe_step(void *);
int64_t mt_bpe_collect(void *, int64_t *);
#endif
