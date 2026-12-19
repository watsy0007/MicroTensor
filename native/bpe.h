#ifndef MT_BPE_H
#define MT_BPE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void *mt_bpe_open(const uint8_t *, int64_t, int64_t, const uint8_t *, int64_t, int64_t, const uint8_t *, int64_t, int, int);
void mt_bpe_close(void *);
int64_t mt_bpe_encode(void *, const uint8_t *, int64_t);
int64_t mt_bpe_id(void *, int64_t);
int mt_bpe_emit(void *, int64_t);
int mt_bpe_finish(void *);
#ifdef __cplusplus
}
#endif
#endif
