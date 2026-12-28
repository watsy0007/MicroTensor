#include "mnist.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { pixels = 784, classes = 10 };
typedef struct {
    uint32_t n, *order;
    unsigned char *images, *labels;
} Dataset;

static int match(FILE *f, uint32_t expected) {
    unsigned char b[4];
    return fread(b,1,4,f)==4 &&
        ((uint32_t)b[0]<<24 | (uint32_t)b[1]<<16 | (uint32_t)b[2]<<8 | b[3]) == expected;
}

static int load(const char *path, uint32_t n, int images, unsigned char *dst) {
    FILE *f = fopen(path,"rb");
    if (!f) return 0;
    size_t bytes = (size_t)n * (images ? pixels : 1);
    int ok = match(f,images ? 2051 : 2049) && match(f,n) &&
             (!images || (match(f,28) && match(f,28))) &&
             fread(dst,1,bytes,f)==bytes && fgetc(f)==EOF && !ferror(f);
    fclose(f);
    return ok;
}

void mt_mnist_close(void *ptr) {
    Dataset *d = ptr;
    if (!d) return;
    free(d->images);
    free(d->labels);
    free(d->order);
    free(d);
}

// Seed zero restores file order. Other seeds give a reproducible permutation.
void mt_mnist_order(void *ptr, int64_t seed) {
    Dataset *d = ptr;
    for (uint32_t i=0; i<d->n; ++i) d->order[i]=i;
    uint32_t x = (uint32_t)seed;
    if (!x) return;
    for (uint32_t i=d->n-1; i>0; --i) {
        x ^= x<<13; x ^= x>>17; x ^= x<<5;
        uint32_t j = (uint32_t)(((uint64_t)x * (i+1)) >> 32);
        uint32_t t = d->order[i];
        d->order[i] = d->order[j];
        d->order[j] = t;
    }
}

void *mt_mnist_open(const char *images, const char *labels, int64_t n) {
    if (n<=0 || n>60000) return NULL;
    Dataset *d = calloc(1,sizeof(*d));
    if (!d) return NULL;
    d->n = (uint32_t)n;
    d->images = malloc(n*pixels);
    d->labels = malloc(n);
    d->order = malloc(n*sizeof(*d->order));
    if (!d->images || !d->labels || !d->order ||
        !load(images,d->n,1,d->images) || !load(labels,d->n,0,d->labels)) goto bad;
    for (int64_t i=0; i<n; ++i) if (d->labels[i]>=classes) goto bad;
    mt_mnist_order(d,0);
    return d;
bad:
    mt_mnist_close(d);
    return NULL;
}

int64_t mt_mnist_batch(void *ptr, int64_t start, int64_t n, float *x, float *y) {
    Dataset *d = ptr;
    if (!d || !x || !y || n<=0 || n>d->n || start<0 || start>d->n-n) return 0;
    memset(y,0,n*classes*sizeof(float));
    for (int64_t i=0; i<n; ++i) {
        uint32_t row = d->order[start+i];
        for (int j=0; j<pixels; ++j) x[i*pixels+j] = d->images[row*pixels+j]/255.0f;
        y[i*classes+d->labels[row]] = 1.0f;
    }
    return 1;
}
