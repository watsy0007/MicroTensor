#include <stdint.h>
#include <stddef.h>
#include <math.h>
/* All descriptors use int64_t, offsets in float elements. */
static int64_t offset(int64_t i, int64_t rank, const int64_t *dims, const int64_t *st) {
    int64_t o=0; for(int64_t d=rank;d-->0;) { o+=(i%dims[d])*st[d]; i/=dims[d]; } return o;
}
void mt_fuse_slots(float *out,const float *const *slots,int64_t n,int64_t rank,const int64_t *dims,const int64_t *code,int64_t count,float *stack) {
    int64_t width=rank+2;
    for(int64_t i=0;i<n;i++) { int64_t sp=0;
        for(int64_t j=0;j<count;j++) { const int64_t *p=code+j*width; float b;
            switch(p[0]) {
            case 0: stack[sp++]=slots[p[1]][offset(i,rank,dims,p+2)]; break;
            case 9: stack[sp++]=slots[p[1]][i]; break;
            case 10: stack[sp++]=slots[p[1]][0]; break;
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

#include "session.h"
#if defined(__aarch64__) && defined(__ARM_NEON)
#include <arm_neon.h>
#endif
void mt_matmul13(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
    if(m>0 && ac==1 && br==1) {
        for(int64_t i=0;i<m;i++) {
        const float *row=a+i*ar;
        for(int64_t j=0;j<n;j++) {
            const float *w=b+j*bc; int64_t t=0; float sum=0;
#if defined(__aarch64__) && defined(__ARM_NEON)
            float32x4_t v=vdupq_n_f32(0);
            for(;t+4<=k;t+=4) v=vaddq_f32(v,vmulq_f32(vld1q_f32(row+t),vld1q_f32(w+t)));
            sum=vaddvq_f32(v);
#endif
            for(;t<k;t++) sum+=row[t]*w[t];
            out[i*n+j]=sum;
        }
        }
    } else mt_matmul_strided(out,a,b,m,k,n,ar,ac,br,bc);
}
