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
