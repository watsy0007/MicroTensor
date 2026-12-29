#include "storage.h"
#include <assert.h>
#include <string.h>

// Compare every output bit across vector boundaries and gradient layouts.
static void check_adam(int cols, int rs, int cs, float wd) {
    int n = 3 * cols;
    float w[27], m[27], v[27], grad[64];
    float ref[3][27], actual[3][27];
    float b1 = 0.9f, b2 = 0.999f, u1 = 1-b1, u2 = 1-b2;
    float a = 0.19f, b = 0.001999f, rate = 0.002f, eps = 1e-8f, one = 1;
    for (int i = 0; i < 64; ++i) grad[i] = (i%19-9) / 13.0f;
    for (int i = 0; i < n; ++i) {
        w[i] = (i-12) / 17.0f;
        m[i] = (i-3) / 21.0f;
        v[i] = i / 53.0f;
    }
    mt_moment(ref[1],n,&b1,m,&u1,grad,cols,rs,cs,0);
    mt_moment(ref[2],n,&b2,v,&u2,grad,cols,rs,cs,1);
    mt_adaptive(ref[0],n,w,&rate,ref[1],&a,ref[2],&b,&eps,&one,wd ? &wd : NULL);
    mt_adam_step(actual[0],actual[1],actual[2],w,m,v,grad,&a,&b,n,cols,rs,cs,
                 b1,u1,b2,u2,rate,eps,wd);
    for (int i = 0; i < 3; ++i)
        assert(memcmp(ref[i],actual[i],n*sizeof(float)) == 0);
}

int main(void) {
 for (int cols = 1; cols <= 9; ++cols) {
     check_adam(cols,cols,1,0);
     check_adam(cols,1,3,0.01f);
     check_adam(cols,0,0,0);
 }
 float a[]={1,2,3,4,5}, w[]={1,2,3,4,5,5,4,3,2,1}, out[5], stack[3];
 mt_matmul13(out,a,w,1,5,2,5,1,1,5); assert(out[0]==55 && out[1]==35);
 const float *slots[]={a,w}; int64_t dims[]={5}, code[]={0,0,1,0,1,1,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,code,3,stack); assert(out[0]==2 && out[4]==10);
 int64_t fast[]={9,0,0,10,1,0,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,fast,3,stack); assert(out[0]==2 && out[4]==6);
 return 0;
}
