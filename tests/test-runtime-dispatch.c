#include "cpu_features.h"
#include "activation_q8.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void) {
    uint8_t w[68]={0}; float x[64],d[2],y[2]={0,123}; int8_t q[64];
    for(int b=0;b<2;b++){w[b*34+1]=0x3c; for(int j=0;j<32;j++){w[b*34+2+j]=1;x[b*32+j]=1;}}
    int f=mt_runtime_float_backend(),i=mt_runtime_int_backend();
    assert(mt_activation_quantize(x,64,q,d)==0);
    assert(mt_runtime_float_matvec(f,w,68,x,64,y,1)==0 && y[0]==64 && y[1]==123);
    assert(mt_runtime_int_matvec(i,w,68,q,d,64,y,1)==0 && fabsf(y[0]-64)<0.001f && y[1]==123);
    assert(mt_runtime_int_matvec(99,w,68,q,d,64,y,1)!=0);
    assert(mt_runtime_float_matvec(99,w,68,x,64,y,1)!=0);
    assert(mt_runtime_int_matvec(i,w,67,q,d,64,y,1)!=0);
    if(!f) assert(mt_runtime_float_matvec(1,w,68,x,64,y,1)!=0);
    if(!i) assert(mt_runtime_int_matvec(5,w,68,q,d,64,y,1)!=0);
    printf("runtime dispatch passed: float=%d int=%d\n",f,i);
}
