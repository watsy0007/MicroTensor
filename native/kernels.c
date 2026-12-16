#include <stdint.h>
#include <stddef.h>
#include <math.h>
/* All descriptors use int64_t, offsets in float elements. */
static int64_t offset(int64_t i, int64_t rank, const int64_t *dims, const int64_t *st) {
    int64_t o=0; for(int64_t d=rank;d-->0;) { o+=(i%dims[d])*st[d]; i/=dims[d]; } return o;
}
void mt_fill(float *out,int64_t n,float x) { for(int64_t i=0;i<n;i++) out[i]=x; }
void mt_copy(float *out,const float *a,int64_t n,int64_t rank,const int64_t *dims,const int64_t *st) {
    for(int64_t i=0;i<n;i++) out[i]=a[offset(i,rank,dims,st)];
}
/* Postfix bytecode: 0 load, 1 neg, 2 exp, 3 log, 4 sqrt, 5..8 binary. */
void mt_fuse(float *out,const float *arena,int64_t n,int64_t rank,const int64_t *dims,const int64_t *code,int64_t count,float *stack) {
    int64_t width=rank+2;
    for(int64_t i=0;i<n;i++) { int64_t sp=0;
        for(int64_t j=0;j<count;j++) { const int64_t *p=code+j*width; float b;
            switch(p[0]) {
            case 0: stack[sp++]=arena[p[1]+offset(i,rank,dims,p+2)]; break;
            case 1: stack[sp-1]=-stack[sp-1]; break;
            case 2: stack[sp-1]=expf(stack[sp-1]); break;
            case 3: stack[sp-1]=logf(stack[sp-1]); break;
            case 4: stack[sp-1]=sqrtf(stack[sp-1]); break;
            case 5: b=stack[--sp]; stack[sp-1]+=b; break;
            case 6: b=stack[--sp]; stack[sp-1]-=b; break;
            case 7: b=stack[--sp]; stack[sp-1]*=b; break;
            case 8: b=stack[--sp]; stack[sp-1]/=b; break;
            }
        } out[i]=stack[0];
    }
}
void mt_reduce(float *out,const float *a,int64_t n,int64_t rank,const int64_t *dims,const int64_t *st,int64_t axis,int64_t k,int64_t maximum) {
    for(int64_t i=0;i<n;i++) { int64_t base=offset(i,rank,dims,st); float acc=maximum?-INFINITY:0;
        for(int64_t j=0;j<k;j++) { float x=a[base+j*st[axis]]; acc=maximum?(acc<=x?x:acc):acc+x; } out[i]=acc;
    }
}
void mt_matmul(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n) {
    for(int64_t i=0;i<m;i++) for(int64_t j=0;j<n;j++) { float acc=0; for(int64_t t=0;t<k;t++) acc+=a[i*k+t]*b[t*n+j]; out[i*n+j]=acc; }
}

/* M3.7.5: contiguous head kernels; preserve scalar strided fallback. */
#if defined(__aarch64__) && defined(__ARM_NEON) && !defined(MT_DISABLE_ATTENTION375)
#include <arm_neon.h>
#define MT_ATTN_NEON 1
#endif
static float attention_dot(const float *q,const float *k,int64_t d) {
    int64_t x=0; float z=0;
#ifdef MT_ATTN_NEON
    float32x4_t a=vdupq_n_f32(0), b=a;
    for(;x<=d-8;x+=8) {
        a=vaddq_f32(a,vmulq_f32(vld1q_f32(q+x),vld1q_f32(k+x)));
        b=vaddq_f32(b,vmulq_f32(vld1q_f32(q+x+4),vld1q_f32(k+x+4)));
    }
    z=vaddvq_f32(vaddq_f32(a,b));
#endif
    for(;x<d;x++) z+=q[x]*k[x];
    return z;
}
/* Accumulate across contiguous channels, preserving token order per channel. */
static void attention_values(float *out,const float *p,int64_t ps,const float *v,int64_t vs,int64_t n,int64_t d) {
    int64_t x=0;
#ifndef MT_DISABLE_ATTENTION375
    for(;x<=d-4;x+=4) {
#ifdef MT_ATTN_NEON
        float32x4_t a=vdupq_n_f32(0);
        for(int64_t t=0;t<n;t++) a=vaddq_f32(a,vmulq_n_f32(vld1q_f32(v+t*vs+x),p[t*ps]));
        vst1q_f32(out+x,a);
#else
        float a=0,b=0,c=0,e=0;
        for(int64_t t=0;t<n;t++) { const float *r=v+t*vs+x; float w=p[t*ps]; a+=w*r[0]; b+=w*r[1]; c+=w*r[2]; e+=w*r[3]; }
        out[x]=a; out[x+1]=b; out[x+2]=c; out[x+3]=e;
#endif
    }
#endif
    for(;x<d;x++) { float z=0; for(int64_t t=0;t<n;t++) z+=p[t*ps]*v[t*vs+x]; out[x]=z; }
}

/* Single-query prefix operators. Capacity strides stay fixed; tails are not read. */
static int64_t prefix_extent(const float *slot,int64_t cap) {
    float x=*slot;
    if (!isfinite(x) || x<1 || x>cap || floorf(x)!=x) return 0;
    return (int64_t)x;
}
int64_t mt_prefix_scores(float *o,const float *q,const float *k,const float *slot,int64_t h,int64_t j,int64_t d,int64_t cap,const int64_t *qs,const int64_t *ks) {
    int64_t n=prefix_extent(slot,cap); if (!n) return 0;
    float scale=1.0f/sqrtf((float)d);
    for(int64_t a=0;a<h;a++) for(int64_t t=0;t<n;t++) {
        float sum=0;
        if(qs[2]==1 && ks[2]==1) sum=attention_dot(q+a*qs[1],k+t*ks[0]+(a/(h/j))*ks[1],d);
        else for(int64_t b=0;b<d;b++) sum+=q[a*qs[1]+b*qs[2]]*k[t*ks[0]+(a/(h/j))*ks[1]+b*ks[2]];
        o[a*cap+t]=sum*scale;
    }
    return 1;
}
int64_t mt_prefix_softmax(float *o,const float *x,const float *slot,int64_t h,int64_t cap,const int64_t *st) {
    int64_t n=prefix_extent(slot,cap); if (!n) return 0;
    for(int64_t a=0;a<h;a++) {
        float mx=-INFINITY,sum=0;
        for(int64_t t=0;t<n;t++) { float z=x[a*st[0]+t*st[1]]; if(z>mx) mx=z; }
        for(int64_t t=0;t<n;t++) { float z=expf(x[a*st[0]+t*st[1]]-mx); o[a*cap+t]=z; sum+=z; }
        for(int64_t t=0;t<n;t++) o[a*cap+t]/=sum;
    }
    return 1;
}
int64_t mt_prefix_values(float *o,const float *p,const float *v,const float *slot,int64_t h,int64_t j,int64_t d,int64_t cap,const int64_t *ps,const int64_t *vs) {
    int64_t n=prefix_extent(slot,cap); if (!n) return 0;
    (void)cap;
    for(int64_t a=0;a<h;a++) {
        if(vs[2]==1) { attention_values(o+a*d,p+a*ps[0],ps[1],v+(a/(h/j))*vs[1],vs[0],n,d); continue; }
        for(int64_t b=0;b<d;b++) {
        float sum=0; for(int64_t t=0;t<n;t++) sum+=p[a*ps[0]+t*ps[1]]*v[t*vs[0]+(a/(h/j))*vs[1]+b*vs[2]];
        o[a*d+b]=sum;
        }
    }
    return 1;
}

#include <stdlib.h>
int64_t mt_argmax(const float *x,int64_t n) {
    if (!x || n<=0) return -1;
    int64_t best=0;
    for(int64_t i=0;i<n;i++) {
        if (!isfinite(x[i])) return -1;
        if(x[i]>x[best]) best=i;
    }
    return best;
}
typedef struct { int64_t id; double w; } mt_candidate;
static int mt_rank(const void *a,const void *b) {
    const mt_candidate *x=a,*y=b;
    if(x->w>y->w) return -1;
    if(x->w<y->w) return 1;
    return (x->id>y->id)-(x->id<y->id);
}
int64_t mt_sample(const float *x,int64_t n,float temp,int64_t k,float p,int64_t seed,int64_t *next) {
    if(!next || !isfinite(temp) || temp<0 || k<0 || !isfinite(p) || p<=0 || p>1 || seed<1 || seed>2147483646) return -1;
    int64_t best=mt_argmax(x,n);
    if(best<0) return -1;
    if(temp==0) { *next=seed; return best; }
    if((uint64_t)n>SIZE_MAX/sizeof(mt_candidate)) return -1;
    mt_candidate *a=malloc((size_t)n*sizeof(*a));
    if(!a) return -1;
    for(int64_t i=0;i<n;i++) { a[i].id=i; a[i].w=x[i]; }
    qsort(a,(size_t)n,sizeof(*a),mt_rank);
    if(k>0 && k<n) n=k;
    double total=0;
    for(int64_t i=0;i<n;i++) { a[i].w=exp((a[i].w-(double)x[best])/(double)temp); total+=a[i].w; }
    double threshold=(double)p*total, kept=0;
    int64_t count=0;
    do { kept+=a[count++].w; } while(count<n && kept<threshold);
    int64_t state=(16807*seed)%2147483647;
    double u=((double)state/2147483647.0)*kept;
    int64_t result=a[count-1].id;
    for(int64_t i=0;i<count-1;i++) { if(u<a[i].w) { result=a[i].id; break; } u-=a[i].w; }
    free(a); *next=state; return result;
}

/* Contiguous causal batch attention. Scratch: cap floats, caller owned. */
int64_t mt_batch_attention(float *out,const float *q,const float *k,const float *v,float *s,int64_t cap,int64_t batch,int64_t h,int64_t j,int64_t d,int64_t start) {
    if (!out || !q || !k || !v || !s || cap<=0 || batch<=0 || batch>cap || h<=0 || j<=0 || h%j || d<=0 || start<0 || start>cap-batch) return 0;
    if (h>INT64_MAX/d || j>INT64_MAX/d || batch>INT64_MAX/(h*d) || cap>INT64_MAX/(j*d)) return 0;
    float scale=1.0f/sqrtf((float)d);
    for (int64_t r=0;r<batch;r++) for (int64_t a=0;a<h;a++) {
        int64_t n=start+r+1, g=a/(h/j);
        const float *qr=q+(r*h+a)*d;
        float mx=-INFINITY, sum=0;
        for (int64_t t=0;t<n;t++) {
            const float *kr=k+(t*j+g)*d;
            float z=attention_dot(qr,kr,d);
            s[t]=z*scale; if(s[t]>mx) mx=s[t];
        }
        for (int64_t t=0;t<n;t++) { s[t]=expf(s[t]-mx); sum+=s[t]; }
        for (int64_t t=0;t<n;t++) s[t]/=sum;
        attention_values(out+(r*h+a)*d,s,1,v+g*d,j*d,n,d);
    }
    return 1;
}
