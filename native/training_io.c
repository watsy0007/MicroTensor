#define _POSIX_C_SOURCE 200809L
#include "training_io.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// Local little-endian FP32 format. All lengths come from the compiled
// program. FNV-1a detects accidental damage, not malicious changes.
typedef struct { FILE *f; int load; uint64_t sum; } Stream;

static int transfer(Stream *s, void *p, size_t n) {
    if (s->load) {
        if (fread(p,1,n,s->f)!=n) return 0;
    } else if (fwrite(p,1,n,s->f)!=n) return 0;
    const unsigned char *bytes = p;
    for (size_t i=0; i<n; ++i)
        s->sum = (s->sum ^ bytes[i]) * UINT64_C(1099511628211);
    return 1;
}

static int content(Stream *s, const char *spec, int64_t *step,
                   int64_t count, float **data, const int64_t *sizes) {
    char magic[8] = "MTTRN01";
    uint64_t bytes = strlen(spec);
    if (!transfer(s,magic,sizeof magic) || memcmp(magic,"MTTRN01",8) ||
        !transfer(s,step,8) || *step<0 || !transfer(s,&bytes,8) ||
        bytes!=strlen(spec)) return 0;
    if (s->load) {
        char *buf = malloc(bytes);
        int ok = buf && transfer(s,buf,bytes) && !memcmp(buf,spec,bytes);
        free(buf);
        if (!ok) return 0;
    } else if (!transfer(s,(void *)spec,bytes)) return 0;
    for (int64_t i=0; i<count; ++i) {
        if (sizes[i]<=0 || (uint64_t)sizes[i]>SIZE_MAX/sizeof(float) ||
            !transfer(s,data[i],sizes[i]*sizeof(float))) return 0;
        for (int64_t j=0; j<sizes[i]; ++j)
            if (!isfinite(data[i][j])) return 0;
    }
    uint64_t stored;
    if (s->load)
        return fread(&stored,1,8,s->f)==8 && stored==s->sum &&
               fgetc(s->f)==EOF && !ferror(s->f);
    return fwrite(&s->sum,1,8,s->f)==8;
}

// Negative step requests a read into the inactive bank. Never write a
// partial snapshot over the previous file.
int64_t mt_training_io(const char *path, const char *spec, int64_t step,
                       int64_t count, float **data, const int64_t *sizes) {
    const uint32_t endian = 1;
    if (*(const unsigned char *)&endian!=1 || sizeof(float)!=4 || !*path) return -1;
    Stream s = {NULL, step<0, UINT64_C(14695981039346656037)};
    char *tmp = NULL;
    if (s.load) s.f = fopen(path,"rb");
    else {
        tmp = malloc(strlen(path)+12);
        if (!tmp) return -1;
        sprintf(tmp,"%s.tmp.XXXXXX",path);
        int fd = mkstemp(tmp);
        if (fd<0) { free(tmp); return -1; }
        s.f = fdopen(fd,"wb");
        if (!s.f) close(fd);
    }
    int ok = s.f && content(&s,spec,&step,count,data,sizes);
    if (ok && !s.load) ok = fflush(s.f)==0 && fsync(fileno(s.f))==0;
    if (s.f && fclose(s.f)) ok = 0;
    if (tmp) {
        if (!ok || rename(tmp,path)) { unlink(tmp); ok = 0; }
        free(tmp);
    }
    return ok ? step : -1;
}

// The CPU build exercises the same packed layout as the Metal session.
int64_t mt_training_arena_enabled(void) {
    const char *mode = getenv("MT_TRAIN_ARENA");
    return mode && !strcmp(mode, "1");
}

#ifndef MT_TRAIN_METAL
float *mt_training_arena_alloc(int64_t n) {
    if (n <= 0 || (uint64_t)n > SIZE_MAX / sizeof(float)) return NULL;
    void *p = NULL;
    if (posix_memalign(&p, 256, n * sizeof(float))) return NULL;
    return memset(p, 0, n * sizeof(float));
}

void mt_training_arena_free(float *p) { free(p); }
#endif
