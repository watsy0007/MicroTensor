#include "forward_ops.h"
#include <math.h>
#include <string.h>
void mt_fw_copy(int64_t n,const float *a,float *b){memmove(b,a,(size_t)n*sizeof(float));}
void mt_fw_add(int64_t n,const float *a,float *b){for(int64_t i=0;i<n;i++)b[i]+=a[i];}
void mt_fw_norm(int64_t n,int64_t heads,double eps,const float *w,float *x){for(int64_t h=0;h<heads;h++){float *p=x+h*n;double s=0;for(int64_t i=0;i<n;i++)s+=(double)p[i]*p[i];float scale=(float)(1/sqrt(s/n+eps));for(int64_t i=0;i<n;i++)p[i]=p[i]*scale*w[i];}}
void mt_fw_gate(int64_t n,float *g,const float *u){for(int64_t i=0;i<n;i++){float a=g[i],e=expf(-fabsf(a));g[i]=(a>=0?a/(1+e):a*e/(1+e))*u[i];}}
void mt_fw_rope(int64_t n,int64_t heads,int64_t pos,double theta,int64_t neox,float *x){for(int64_t j=0;j<n/2;j++){double angle=pos/pow(theta,2.0*j/n);float c=(float)cos(angle),s=(float)sin(angle);for(int64_t h=0;h<heads;h++){int64_t a=h*n+(neox?j:2*j),b=neox?a+n/2:a+1;float u=x[a],v=x[b];x[a]=u*c-v*s;x[b]=u*s+v*c;}}}
#if defined(__aarch64__) && !defined(MT_ATTENTION_ORDERED)
#include <arm_neon.h>
#endif
/* AArch64 uses four FP64 vector accumulators; the reference accumulates
 * products in feature order. MT_ATTENTION_ORDERED selects the reference. */
static inline double dot_ordered(int64_t n, const float *q, const float *key)
{
#if defined(__aarch64__) && !defined(MT_ATTENTION_ORDERED)
    int64_t j = 0;
    double sum = 0;
    float64x2_t a = vdupq_n_f64(0), b = a, c = a, d = a;
    for (; j <= n - 8; j += 8) {
        float32x4_t x = vld1q_f32(q+j), y = vld1q_f32(key+j);
        float32x4_t z = vld1q_f32(q+j+4), w = vld1q_f32(key+j+4);
        a = vaddq_f64(a, vmulq_f64(vcvt_f64_f32(vget_low_f32(x)), vcvt_f64_f32(vget_low_f32(y))));
        b = vaddq_f64(b, vmulq_f64(vcvt_high_f64_f32(x), vcvt_high_f64_f32(y)));
        c = vaddq_f64(c, vmulq_f64(vcvt_f64_f32(vget_low_f32(z)), vcvt_f64_f32(vget_low_f32(w))));
        d = vaddq_f64(d, vmulq_f64(vcvt_high_f64_f32(z), vcvt_high_f64_f32(w)));
    }
    sum = vaddvq_f64(vaddq_f64(vaddq_f64(a,b),vaddq_f64(c,d)));
    for (; j < n; ++j)
        sum += (double)q[j] * key[j];
    return sum;
#else
    double sum = 0;
    int64_t j = 0;
    for (; j <= n - 8; j += 8) {
        double p[8];
        for (int i = 0; i < 8; ++i)
            p[i] = (double)q[j+i] * key[j+i];
        for (int i = 0; i < 8; ++i)
            sum += p[i];
    }
    for (; j < n; ++j)
        sum += (double)q[j] * key[j];
    return sum;
#endif
}
void mt_fw_attend(int64_t k,int64_t h,int64_t kv,int64_t count,int64_t layer,int64_t pos,const float *q,const float *key,const float *v,float *kc,float *vc,float *scores,float *out){int64_t width=kv*k;kc+=layer*count*width;vc+=layer*count*width;memcpy(kc+pos*width,key,(size_t)width*sizeof(float));memcpy(vc+pos*width,v,(size_t)width*sizeof(float));for(int64_t head=0;head<h;head++){int64_t base=(head/(h/kv))*k;float top=-INFINITY;for(int64_t t=0;t<=pos;t++){double sum=dot_ordered(k, q + head*k, kc + t*width + base);scores[t]=(float)(sum/sqrt((double)k));if(scores[t]>top)top=scores[t];}double total=0;for(int64_t t=0;t<=pos;t++){scores[t]=(float)exp((double)(scores[t]-top));total+=scores[t];}
        double acc[k];

        for (int64_t j = 0; j < k; j++)
            acc[j] = 0;

        for (int64_t t = 0; t <= pos; t++) {
            const float *row = vc + t * width + base;
            const double score = scores[t];

            for (int64_t j = 0; j < k; j++)
                acc[j] += score * row[j];
        }

        for (int64_t j = 0; j < k; j++)
            out[head*k+j] = (float)(acc[j] / total);
}}
