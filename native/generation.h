#ifndef MT_GENERATION_H
#define MT_GENERATION_H
#include <stdint.h>
int64_t mt_greedy_token(const float *logits, int64_t n);
#endif
