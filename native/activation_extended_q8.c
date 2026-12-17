#include "activation_extended_q8.h"
#include <math.h>
#include <stddef.h>
static int width_ok(int64_t n) { return n>0 && n%32==0 && (uint64_t)n<=SIZE_MAX/sizeof(float) && n/32<=INT64_MAX/34; }
static int input_ok(const float *x,int64_t n) {
    if(!x||!width_ok(n)) return 0;
    for(int64_t i=0;i<n;++i) if(!isfinite(x[i])) return 0;
    return 1;
}
static float quant(const double *x,int8_t *q) {
    double m=0; for(int j=0;j<32;++j) m=fmax(m,fabs(x[j]));
    float s=(float)(m/127.0);
    if(m>0 && s==0) s=(float)m;
    for(int j=0;j<32;++j) q[j]=(int8_t)(s==0?0:fmax(-127,fmin(127,round(x[j]/s))));
    return s;
}
int mt_dual_quantize(const float *x,int64_t n,int8_t *q,float *d,int8_t *q2,float *d2) {
    if(!q||!d||!q2||!d2||!input_ok(x,n)) return -1;
    for(int64_t b=0;b<n/32;++b) {
        double a[32]; for(int j=0;j<32;++j) a[j]=x[b*32+j];
        d[b]=quant(a,q+b*32);
        for(int j=0;j<32;++j) a[j]-=(double)d[b]*q[b*32+j];
        d2[b]=quant(a,q2+b*32);
    } return 0;
}
int mt_outlier_quantize(const float *x,int64_t n,int8_t *q,float *d,uint8_t *idx,float *v) {
    if(!q||!d||!idx||!v||!input_ok(x,n)) return -1;
    for(int64_t b=0;b<n/32;++b) {
        double a[32],m=0,second=0; int k=0;
        for(int j=0;j<32;++j) { a[j]=x[b*32+j]; double z=fabs(a[j]); if(z>m){second=m;m=z;k=j;} else if(z>second) second=z; }
        idx[b]=255; v[b]=0;
        if(m>4*second) { idx[b]=(uint8_t)k; v[b]=(float)a[k]; a[k]=0; }
        d[b]=quant(a,q+b*32);
    } return 0;
}
static float half(const uint8_t *p) {
    unsigned h=p[0]|((unsigned)p[1]<<8),e=(h>>10)&31,m=h&1023;
    float v=e==31?(m?NAN:INFINITY):e?ldexpf((float)(1024+m),(int)e-25):ldexpf((float)m,-24);
    return h&32768?-v:v;
}
static int shape(const uint8_t *w,int64_t bytes,const int8_t *q,const float *d,int64_t n,float *y,int64_t rows) {
    if(!w||!q||!d||!y||!width_ok(n)||bytes<=0||rows<=0||(uint64_t)bytes>SIZE_MAX||(uint64_t)rows>SIZE_MAX/sizeof(float)) return 0;
    int64_t rb=n/32*34; return bytes%rb==0 && bytes/rb==rows;
}
static int signed_byte(uint8_t x) { return x<128?x:(int)x-256; }
int mt_dual_matvec(const uint8_t *w,int64_t bytes,const int8_t *q,const float *d,const int8_t *q2,const float *d2,int64_t n,float *y,int64_t rows) {
    if(!q2||!d2||!shape(w,bytes,q,d,n,y,rows)) return -1;
    for(int64_t r=0;r<rows;++r) { double sum=0;
        for(int64_t b=0;b<n/32;++b) { const uint8_t *p=w+(r*(n/32)+b)*34; int32_t a=0,c=0;
            for(int j=0;j<32;++j) { int z=signed_byte(p[j+2]); a+=z*q[b*32+j]; c+=z*q2[b*32+j]; }
            sum+=(double)half(p)*((double)d[b]*a+(double)d2[b]*c);
        } y[r]=(float)sum;
    } return 0;
}
int mt_outlier_matvec(const uint8_t *w,int64_t bytes,const int8_t *q,const float *d,const uint8_t *idx,const float *v,int64_t n,float *y,int64_t rows) {
    if(!idx||!v||!shape(w,bytes,q,d,n,y,rows)) return -1;
    for(int64_t b=0;b<n/32;++b) if(idx[b]>=32 && idx[b]!=255) return -1;
    for(int64_t r=0;r<rows;++r) { double sum=0;
        for(int64_t b=0;b<n/32;++b) { const uint8_t *p=w+(r*(n/32)+b)*34; int32_t a=0; int z=0;
            for(int j=0;j<32;++j) { int k=signed_byte(p[j+2]); a+=k*q[b*32+j]; if(j==idx[b]) z=k; }
            sum+=(double)half(p)*((double)d[b]*a+(double)v[b]*z);
        } y[r]=(float)sum;
    } return 0;
}
