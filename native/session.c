#include <stdint.h>
#if defined(__aarch64__) && defined(__ARM_NEON)
#include <arm_neon.h>
#endif
void mt_matmul_strided(float *out,const float *a,const float *b,int64_t m,int64_t k,int64_t n,int64_t ar,int64_t ac,int64_t br,int64_t bc) {
    for(int64_t i=0;i<m;i++) {
        int64_t j=0;
#if defined(__aarch64__) && defined(__ARM_NEON)
        if(bc==1) for(;j+4<=n;j+=4) {
            float32x4_t v=vdupq_n_f32(0);
            for(int64_t t=0;t<k;t++) v=vaddq_f32(v,vmulq_n_f32(vld1q_f32(b+t*br+j),a[i*ar+t*ac]));
            vst1q_f32(out+i*n+j,v);
        }
#endif
        for(;j<n;j++) {float acc=0; for(int64_t t=0;t<k;t++) acc+=a[i*ar+t*ac]*b[t*br+j*bc]; out[i*n+j]=acc;}
    }
}
