/* Experiment only. Two contiguous tokens share each Q8_0 block.
 * Keep opt4's four independent block chains for each activation component. */
static inline float32x4_t pair_update(float32x4_t acc, int8x16_t lo,
                                    int8x16_t hi, const int8_t *q, float s) {
    int32x4_t z=vdotq_s32(vdupq_n_s32(0),lo,vld1q_s8(q));
    z=vdotq_s32(z,hi,vld1q_s8(q+16));
    return vfmaq_n_f32(acc,vcvtq_f32_s32(z),s);
}

int mt_dual_pair_impl(const uint8_t *w,int64_t k,const int8_t *q,const float *d,
                      const int8_t *q2,const float *d2,float *y,int64_t n) {
    const int64_t blocks=k/32;
    for(int64_t r=0;r<n;r++) {
        float32x4_t a[4]={0},b[4]={0},c[4]={0},e[4]={0};
        const int64_t end=blocks-blocks%4;
        /* Constant indices let the compiler keep all 16 sums in registers. */
#define MT_PAIR_BLOCK(J) do { \
            int64_t v=u+blocks; \
            int8x16_t lo=vld1q_s8((const int8_t*)w+2); \
            int8x16_t hi=vld1q_s8((const int8_t*)w+18); \
            float s=scale(w); \
            a[J]=pair_update(a[J],lo,hi,q+32*u,s*d[u]); \
            b[J]=pair_update(b[J],lo,hi,q2+32*u,s*d2[u]); \
            c[J]=pair_update(c[J],lo,hi,q+32*v,s*d[v]); \
            e[J]=pair_update(e[J],lo,hi,q2+32*v,s*d2[v]); \
            ++u; w+=34; \
        } while(0)
        int64_t u=0;
        while(u<end) {
            MT_PAIR_BLOCK(0);
            MT_PAIR_BLOCK(1);
            MT_PAIR_BLOCK(2);
            MT_PAIR_BLOCK(3);
        }
        while(u<blocks) MT_PAIR_BLOCK(0);
#undef MT_PAIR_BLOCK
        float32x4_t x0=vdupq_n_f32(0),x1=x0;
        for(int j=0;j<4;j++) {
            x0=vaddq_f32(x0,vaddq_f32(a[j],b[j]));
            x1=vaddq_f32(x1,vaddq_f32(c[j],e[j]));
        }
        y[r]=vaddvq_f32(x0);
        y[n+r]=vaddvq_f32(x1);
    }
    return 0;
}
