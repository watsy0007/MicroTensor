#define _POSIX_C_SOURCE 200809L
#include "activation_extended_q8.h"
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <math.h>
#include <string.h>
#ifndef MT_TEST_EMULATION
#include <sys/auxv.h>
#include <asm/hwcap.h>
#endif
#define CHECK(c) do { if(!(c)){fprintf(stderr,"FAIL %d %s\n",__LINE__,#c);exit(1);} } while(0)
typedef int kernel(const uint8_t*,int64_t,const int8_t*,const float*,const int8_t*,const float*,float*,int64_t);
extern kernel mt_dual_opt4_impl,mt_dual_pair_impl;
typedef struct {
    int m,k,n;
    uint8_t *w;
    float *x,*d,*d2;
    int8_t *q,*q2;
} Batch;
static void prepare(Batch p) {
    for(int i=0;i<p.m;i++) {
        int u=i*p.k;
        CHECK(!mt_dual_quantize(p.x+u,p.k,p.q+u,p.d+u/32,p.q2+u,p.d2+u/32));
    }
}
static void project(Batch p,int paired,float *y) {
    for(int i=0;i<p.m;) {
        int u=i*p.k, two=paired && i+1<p.m;
        kernel *f=two?mt_dual_pair_impl:mt_dual_opt4_impl;
        CHECK(!f(p.w,p.k,p.q+u,p.d+u/32,p.q2+u,p.d2+u/32,y+i*p.n,p.n));
        i+=1+two;
    }
}
static double now(void) {
    struct timespec ts;
    CHECK(!clock_gettime(CLOCK_MONOTONIC,&ts));
    return ts.tv_sec*1e3+ts.tv_nsec*1e-6;
}
static uint32_t seed=19;
static uint32_t rnd(void) { seed=seed*1664525u+1013904223u; return seed>>8; }
static void run(int m,int k,int n,int bench) {
    int size=m*k,bytes=n*(k/32)*34;
    Batch p={m,k,n,malloc(bytes),malloc(size*4),malloc(size/8),malloc(size/8),malloc(size),malloc(size)};
    float *ref=malloc(m*n*4),*y=malloc(m*n*4);
    CHECK(p.w&&p.x&&p.d&&p.d2&&p.q&&p.q2&&ref&&y);
    for(int i=0;i<size;i++) p.x[i]=((int)rnd()-8388608)/8388608.f;
    if(!bench) memset(p.x,0,32*sizeof(float));
    for(int i=0;i<bytes;i+=34) {
        unsigned h=0x1800+(rnd()%0xc00);
        p.w[i]=h&255; p.w[i+1]=h>>8;
        for(int j=2;j<34;j++) p.w[i+j]=rnd()&255;
    }
    prepare(p);
    project(p,0,ref);
    project(p,1,y);
    for(int i=0;i<m*n;i++) CHECK(isfinite(y[i]) && !memcmp(y+i,ref+i,4));
    if(!bench) {
        for(int i=0;i<m;i++) {
            int u=i*k;
            CHECK(!mt_dual_matvec(p.w,bytes,p.q+u,p.d+u/32,p.q2+u,p.d2+u/32,k,y+i*n,n));
        }
        for(int i=0;i<m*n;i++) CHECK(fabsf(ref[i]-y[i])<1e-4f*(1+fabsf(y[i])));
    } else {
        double t[5][7];
        for(int r=0;r<8;r++) for(int j=0;j<5;j++) {
            int a=(r%2)?4-j:j;
            double start=now();
            if(a>=2) prepare(p);
            if(a<4) project(p,a%2,y);
            double dt=now()-start;
            if(r) t[a][r-1]=dt;
        }
        for(int a=0;a<5;a++) for(int i=1;i<7;i++)
            for(int j=i;j>0 && t[a][j]<t[a][j-1];j--) {
                double tmp=t[a][j];t[a][j]=t[a][j-1];t[a][j-1]=tmp;
            }
        printf("M=%d K=%d N=%d bitwise=1 quant_ms=%.4f d4_ms=%.4f pair_ms=%.4f kernel=%.3fx d4_total_ms=%.4f pair_total_ms=%.4f total=%.3fx\n",
            m,k,n,t[4][3],t[0][3],t[1][3],t[0][3]/t[1][3],t[2][3],t[3][3],t[2][3]/t[3][3]);
    }
    free(p.w);free(p.x);free(p.q);free(p.q2);free(p.d);free(p.d2);free(y);free(ref);
}
int main(void) {
#ifndef MT_TEST_EMULATION
    unsigned long need=HWCAP_ASIMD|HWCAP_FPHP|HWCAP_ASIMDHP|HWCAP_ASIMDDP;
    CHECK((getauxval(AT_HWCAP)&need)==need);
#endif
    int ms[]={1,2,3,5,8,31,32};
    for(int i=0;i<7;i++) for(int b=1;b<=9;b++) run(ms[i],32*b,13,0);
    puts("Dual pair contract 63/63 PASS");
#ifndef MT_TEST_EMULATION
    int dims[][2]={{1024,1024},{1024,3072},{3072,1024}},batch[]={2,4,8,32};
    for(int i=0;i<3;i++) for(int j=0;j<4;j++) run(batch[j],dims[i][0],dims[i][1],1);
    puts("Dual pair benchmark PASS");
#endif
}
