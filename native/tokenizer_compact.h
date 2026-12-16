#ifndef MT_TOKENIZER_COMPACT_H
#define MT_TOKENIZER_COMPACT_H
#include <stdint.h>
void *mt_tok_open(const char *, int64_t);
void mt_tok_close(void *);
int64_t mt_tok_find(void *, const uint8_t *, int64_t);
int64_t mt_tok_pair(void *, int64_t, int64_t);
int64_t mt_tok_len(void *, int64_t);
const uint8_t *mt_tok_bytes(void *, int64_t);
float mt_tok_score(void *, int64_t);
#endif
