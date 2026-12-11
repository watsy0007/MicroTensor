#include "kernels.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void) {
 float a[16]={1,2,3,4,5,6,10,20,30}, out[6], stack[4];
 int64_t dims[]={2,3}, st[]={3,1};
 int64_t code[]={0,0,3,1,0,6,0,1,5,0,0,0,1,0,0,0};
 mt_fuse(out,a,6,2,dims,code,4,stack);
 assert(out[0]==-11 && out[5]==-36);
 int64_t tr[]={3,2}, ts[]={1,3}; mt_copy(out,a,6,2,tr,ts); assert(out[1]==4 && out[4]==3);
 int64_t rd[]={2,1}; mt_reduce(out,a,2,2,rd,st,1,3,0); assert(out[0]==6 && out[1]==15);
 float b[]={7,8,9,10,11,12}; mt_matmul(out,a,b,2,3,2); assert(out[0]==58 && out[3]==154);
 mt_fill(out,6,2); assert(out[5]==2); puts("native kernels: OK"); return 0;
}
