#include "lm.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unicode/utf8.h>

typedef struct {
    int32_t *ids, *chars;
    int64_t vocab, split, valid, batch, time;
} Corpus;

void mt_lm_close(void *ptr) {
    Corpus *c = ptr;
    if (c) { free(c->ids); free(c->chars); free(c); }
}

// IDs follow first appearance. Keep a fingerprint of the exact input bytes
// so a changed corpus cannot silently resume the old sampling schedule.
void *mt_lm_open(const char *path, const char *output, int64_t batch, int64_t time, int64_t *info) {
    struct stat src, dst;
    if (stat(path,&src) || !S_ISREG(src.st_mode) || src.st_size <= 0 || src.st_size > INT32_MAX ||
        batch <= 0 || time <= 0 || batch > INT32_MAX/time ||
        (!stat(output,&dst) && src.st_dev == dst.st_dev && src.st_ino == dst.st_ino)) return NULL;
    int32_t bytes = (int32_t)src.st_size;
    FILE *f = fopen(path,"rb");
    if (!f) return NULL;
    uint8_t *text = malloc(bytes);
    int ok = text && fread(text,1,bytes,f) == (size_t)bytes && fgetc(f) == EOF && !ferror(f);
    fclose(f);
    Corpus *c = calloc(1,sizeof *c);
    int32_t *index = calloc(0x110000,sizeof *index);
    if (!ok || !c || !index) goto fail;
    c->ids = malloc((size_t)bytes * sizeof *c->ids);
    c->chars = malloc((size_t)(bytes < 0x110000 ? bytes : 0x110000) * sizeof *c->chars);
    if (!c->ids || !c->chars) goto fail;
    uint64_t hash = UINT64_C(14695981039346656037);
    for (int32_t i=0; i<bytes; ++i) hash = (hash ^ text[i]) * UINT64_C(1099511628211);
    int64_t n = 0;
    for (int32_t i=0; i<bytes;) {
        UChar32 ch;
        U8_NEXT(text,i,bytes,ch);
        if (ch < 0) goto fail;
        if (!index[ch]) {
            c->chars[c->vocab++] = ch;
            index[ch] = (int32_t)c->vocab;
        }
        c->ids[n++] = index[ch]-1;
    }
    c->batch = batch;
    c->time = time;
    // Reserve complete validation batches and their final next-token target.
    c->valid = (n/10-1)/(batch*time);
    c->split = n-c->valid*batch*time-1;
    if (c->vocab < 2 || c->valid < 1 || c->split <= time) goto fail;
    info[0] = c->vocab;
    info[1] = c->split;
    info[2] = c->valid;
    info[3] = (int64_t)hash;
    free(index);
    free(text);
    return c;
fail:
    free(index);
    free(text);
    mt_lm_close(c);
    return NULL;
}

int64_t mt_lm_char(void *ptr, int64_t id) {
    Corpus *c = ptr;
    return id >= 0 && id < c->vocab ? c->chars[id] : -1;
}

// SplitMix64 indexed by the absolute sample number, with no mutable RNG.
static uint64_t sample(uint64_t seed, uint64_t i) {
    uint64_t z = seed + (i+1)*UINT64_C(0x9e3779b97f4a7c15);
    z = (z ^ (z>>30))*UINT64_C(0xbf58476d1ce4e5b9);
    z = (z ^ (z>>27))*UINT64_C(0x94d049bb133111eb);
    return z ^ (z>>31);
}

// Nonnegative steps sample training windows. -1, -2, ... scan validation.
int64_t mt_lm_batch(void *ptr, int64_t step, int64_t seed, float *x, float *y) {
    Corpus *c = ptr;
    if (step < -c->valid) return 0;
    memset(y,0,(size_t)(c->batch*c->time*c->vocab)*sizeof *y);
    for (int64_t b=0; b<c->batch; ++b) {
        int64_t start = step < 0 ? c->split + ((-step-1)*c->batch+b)*c->time
            : (int64_t)(sample(seed,(uint64_t)step*c->batch+b) % (c->split-c->time));
        for (int64_t t=0; t<c->time; ++t) {
            int64_t i = b*c->time+t;
            x[i] = (float)c->ids[start+t];
            y[i*c->vocab+c->ids[start+t+1]] = 1;
        }
    }
    return 1;
}
