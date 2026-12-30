#pragma once
#include <stdint.h>

void *mt_lm_open(const char *, const char *, int64_t, int64_t, int64_t *);
void mt_lm_close(void *);
int64_t mt_lm_char(void *, int64_t);
int64_t mt_lm_batch(void *, int64_t, int64_t, float *, float *);
