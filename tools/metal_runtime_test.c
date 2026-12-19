#include "metal_runtime.h"
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/mman.h>
#include <time.h>
#define CHECK(x) do { if (!(x)) { fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x); exit(1); } } while(0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec*1e6+t.tv_nsec/1e3; }
static void test(MTMetal *c, MTMetalBuffer *b, size_t n) {
    CHECK(b); float *p=mt_metal_buffer_data(b); CHECK(p);
    for(size_t i=0;i<n;i++) p[i]=(float)i;
    CHECK(mt_metal_add_one(c,b,n,3)==0);
    for(size_t i=0;i<n;i++) CHECK(p[i]==(float)i+3);
}
int main(void) {
    for(int i=0;i<3;i++){ MTMetal *c=mt_metal_create(); CHECK(c); mt_metal_destroy(c); }
    puts("CONTEXT LIFECYCLE: PASS");
    MTMetal *c=mt_metal_create(); CHECK(c);
    long page=sysconf(_SC_PAGESIZE); CHECK(page>0); size_t n=(size_t)page/sizeof(float);
    MTMetalBuffer *b=mt_metal_buffer_alloc(c,page); test(c,b,n);
    CHECK(mt_metal_add_one(c,b,n+1,1)!=0); puts("SHARED BUFFER: PASS");
    void *p=NULL; CHECK(posix_memalign(&p,page,page)==0);
    MTMetalBuffer *w=mt_metal_buffer_wrap(c,p,page); CHECK(w); CHECK(mt_metal_buffer_data(w)==p); test(c,w,n); mt_metal_buffer_free(w); free(p); puts("NOCOPY HEAP: PASS");
    char path[]="/tmp/mt-metal-XXXXXX"; int fd=mkstemp(path); CHECK(fd>=0); unlink(path); CHECK(ftruncate(fd,page)==0);
    p=mmap(NULL,page,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0); CHECK(p!=MAP_FAILED);
    w=mt_metal_buffer_wrap(c,p,page);
    if(w){ CHECK(mt_metal_buffer_data(w)==p); test(c,w,n); mt_metal_buffer_free(w); puts("NOCOPY FILE MMAP: PASS"); } else puts("NOCOPY FILE MMAP: UNSUPPORTED");
    munmap(p,page); close(fd);
    float *data=mt_metal_buffer_data(b); data[0]=0;
    for(int i=0;i<10;i++) CHECK(mt_metal_add_one(c,b,1,1)==0);
    double t=now(); for(int i=0;i<100;i++) CHECK(mt_metal_add_one(c,b,1,1)==0); double single=(now()-t)/100;
    CHECK(data[0]==110); data[0]=0;
    t=now(); for(int i=0;i<10;i++) CHECK(mt_metal_add_one(c,b,1,10)==0); double batch=(now()-t)/100;
    CHECK(data[0]==100); printf("single_us_per_dispatch=%.3f batch10_us_per_dispatch=%.3f speedup=%.3f\n",single,batch,single/batch);
    mt_metal_buffer_free(b); mt_metal_destroy(c); puts("M5.1 CORE: PASS"); return 0;
}
