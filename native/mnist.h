#pragma once
#include <stdint.h>
void *mt_mnist_open(const char *, const char *, int64_t);
void mt_mnist_close(void *);
void mt_mnist_order(void *, int64_t);
int64_t mt_mnist_batch(void *, int64_t, int64_t, float *, float *);
