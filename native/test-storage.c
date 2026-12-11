#include "storage.h"
#include <assert.h>
int main(void) {
 float a[]={1,2,3,4,5}, w[]={1,2,3,4,5,5,4,3,2,1}, out[5], stack[3];
 mt_matmul13(out,a,w,1,5,2,5,1,1,5); assert(out[0]==55 && out[1]==35);
 const float *slots[]={a,w}; int64_t dims[]={5}, code[]={0,0,1,0,1,1,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,code,3,stack); assert(out[0]==2 && out[4]==10);
 int64_t fast[]={9,0,0,10,1,0,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,fast,3,stack); assert(out[0]==2 && out[4]==6);
 return 0;
}
