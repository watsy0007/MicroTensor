#define _FILE_OFFSET_BITS 64
#define _POSIX_C_SOURCE 200809L
#include "checkpoint.h"
#include <stdio.h>
#include <string.h>
#include <limits.h>
#include <sys/types.h>
static uint32_t le(const unsigned char *b) { return (uint32_t)b[0] | (uint32_t)b[1]<<8 | (uint32_t)b[2]<<16 | (uint32_t)b[3]<<24; }
int64_t mt_checkpoint_header(const char *path, int64_t *h) {
    FILE *f=fopen(path,"rb"); if (!f) return -1;
    unsigned char b[28]; int64_t n=-1;
    if (fread(b,1,28,f)==28 && fseeko(f,0,SEEK_END)==0) {
        n=ftello(f); for(int i=0;i<7;i++) { uint32_t u=le(b+4*i); h[i]=(int64_t)u-(u>INT32_MAX?INT64_C(4294967296):0); }
    }
    fclose(f); return n;
}
int64_t mt_checkpoint_read(const char *path,int64_t off,int64_t n,float *out) {
    if(off<0 || n<0 || sizeof(float)!=4) return -1;
    FILE *f=fopen(path,"rb"); if(!f) return -1;
    int64_t ok=-1; unsigned char b[4096];
    if(fseeko(f,(off_t)off,SEEK_SET)==0) {
        ok=0; while(n>0) { size_t k=n>1024?1024:(size_t)n; if(fread(b,4,k,f)!=k){ok=-1;break;}
            for(size_t i=0;i<k;i++){uint32_t u=le(b+4*i); memcpy(out+i,&u,4);} out+=k;n-=k; }
    } fclose(f); return ok;
}
