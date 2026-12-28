#define _POSIX_C_SOURCE 200809L
#include "projection.h"
#include "storage.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define CHECK(c) do { if (!(c)) { fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#c); exit(1); } } while (0)
static uint32_t seed=7;
static float *data(int count) {
    float *p=malloc(count*sizeof *p);
    CHECK(p);
    for(int i=0;i<count;i++) {
        seed=1664525u*seed+1013904223u;
        p[i]=((int)(seed>>8)-8388608)/8388608.0f;
    }
    return p;
}
static double now(void) {
    struct timespec t;
    CHECK(clock_gettime(CLOCK_MONOTONIC,&t)==0);
    return t.tv_sec+1e-9*t.tv_nsec;
}
static double median(double *a) {
    for(int i=1;i<7;i++)
        for(int j=i;j>0 && a[j]<a[j-1];j--) {
            double t=a[j]; a[j]=a[j-1]; a[j-1]=t;
        }
    return a[3];
}
static void run(int m,int k,int n,int bench) {
    float *x=data(m*k), *w=data(n*k), *ref=data(m*n);
    float *out[]={data(m*n),data(m*n),data(m*n)};
    for(int i=0;i<m;i++) for(int j=0;j<n;j++) {
        float s=0;
        for(int t=0;t<k;t++) s+=x[i*k+t]*w[j*k+t];
        ref[i*n+j]=s;
    }
    int tiled=mt_storage_gemm4_available(m,k);
    printf("M=%d K=%d N=%d tile4=%d",m,k,n,tiled);
    for(int a=0;a<3;a++) {
        CHECK(!mt_project_f32(a,x,w,out[a],m,k,n));
        double err=0,norm=0,maxabs=0;
        for(int i=0;i<m*n;i++) {
            double d=(double)out[a][i]-ref[i];
            CHECK(isfinite(d));
            err+=d*d; norm+=(double)ref[i]*ref[i];
            maxabs=fmax(maxabs,fabs(d));
        }
        double l2=sqrt(err/fmax(norm,1e-30));
        if(a<2) printf(" %s(l2=%.3g max=%.3g)",a?"storage":"gemv",l2,maxabs);
        CHECK(l2<1e-5 && maxabs<1e-3);
    }
    CHECK(!memcmp(out[2],out[tiled],m*n*sizeof(float)));
    printf(" bitwise=%d",!memcmp(out[0],out[1],m*n*sizeof(float)));
    if(bench) {
        double times[2][7];
        for(int r=0;r<8;r++) for(int j=0;j<2;j++) {
            int a=(r+j)%2;
            double start=now();
            CHECK(!mt_project_f32(a,x,w,out[a],m,k,n));
            if(r) times[a][r-1]=1000*(now()-start);
        }
        double g=median(times[0]),s=median(times[1]);
        printf(" gemv_ms=%.4f storage_ms=%.4f speedup=%.3fx",g,s,g/s);
    }
    puts("");
    for(int a=0;a<3;a++) free(out[a]);
    free(x); free(w); free(ref);
}
static void packed(void) {
    enum { K=96, N=5, M=33, bytes=N*(K/32)*34 };
    uint8_t raw[bytes+1], *w=raw+1;  /* unaligned GGUF source */
    float x[M*K], y[M*N+1];
    for(int i=0;i<M*K;i++) x[i]=(float)(i%29-14)/16;
    for(int b=0;b<bytes/34;b++) {
        w[34*b]=0;
        w[34*b+1]=(uint8_t)(0x34+4*(b%3)); /* 0.25, 0.5, 1 */
        for(int j=0;j<32;j++) w[34*b+2+j]=(uint8_t)(b*43+j*17);
    }
    CHECK(mt_project_q8(x,w,y,bytes-1,M,K,N));
    CHECK(mt_project_q8(x,w,y,bytes,M,K-1,N));
    CHECK(mt_project_q8(x,w,y,bytes,INT64_MAX,K,N));
    CHECK(mt_project_q8(x,w,x+1,bytes,M,K,N));
    for(int m=1;m<=M;m++) {
        y[m*N]=12345;
        CHECK(!mt_project_q8(x,w,y,bytes,m,K,N));
        CHECK(y[m*N]==12345);
        for(int i=0;i<m;i++) for(int j=0;j<N;j++) {
            double ref=0;
            for(int a=0;a<K;a++) {
                int b=j*3+a/32;
                int q=(b*43+(a%32)*17)%256;
                ref+=(q<128?q:q-256)*(0.25*(1<<(b%3)))*x[i*K+a];
            }
            CHECK(y[i*N+j]==ref);
        }
    }
    puts("Q8_0 projection 1..33 PASS");
}
int main(int argc,char **argv) {
    packed();
    float x[8]={1,2,3,4,5,6},w[8]={1,0,2,0,1,-1},y[4];
    CHECK(!mt_project_f32(MT_PROJ_STORAGE,x,w,y,2,3,2));
    CHECK(y[0]==7 && y[1]==-1 && y[2]==16 && y[3]==-1);
    CHECK(mt_project_f32(MT_PROJ_AUTO,x,w,x+1,2,3,2));
    CHECK(mt_project_f32(MT_PROJ_AUTO,x,w,w,2,3,2));
    CHECK(mt_project_f32(MT_PROJ_AUTO,x,w,y,0,3,2));
    CHECK(mt_project_f32(MT_PROJ_AUTO,x,w,y,2,INT64_MAX,2));
    CHECK(mt_project_f32(99,x,w,y,2,3,2));
    CHECK(mt_project_f32(MT_PROJ_AUTO,NULL,w,y,2,3,2));
    int ms[]={1,2,3,4,5,7,8,31,32,33},ks[]={1,63,64,65,67,1024};
    for(int i=0;i<10;i++) for(int j=0;j<6;j++) run(ms[i],ks[j],7,0);
    puts("Projection contract PASS");
    if(argc==2 && !strcmp(argv[1],"bench")) {
        int dims[][2]={{576,576},{576,1536},{1536,576},{1024,1024},{1024,3072},{3072,1024}};
        int batch[]={1,4,8,16,32};
        for(int i=0;i<6;i++) for(int j=0;j<5;j++)
            run(batch[j],dims[i][0],dims[i][1],1);
        puts("Projection benchmark PASS");
    }
}
