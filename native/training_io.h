#pragma once
#include <stdint.h>
int64_t mt_training_io(const char *, const char *, int64_t, int64_t, float **, const int64_t *);
int64_t mt_training_arena_enabled(void);
float *mt_training_arena_alloc(int64_t);
void mt_training_arena_free(float *);
