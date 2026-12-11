#include "session.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
 float a[]={1,2,3,4,5,6}, out[10];
 mt_matmul_strided(out,a,a,2,3,2,3,1,1,3);
 assert(out[0]==14 && out[1]==32 && out[2]==32 && out[3]==77);
 float b[]={1,2,3,4,5, 1,2,3,4,5, 1,2,3,4,5};
 mt_matmul_strided(out,a,b,2,3,5,3,1,5,1);
 for(int i=0;i<5;i++){assert(out[i]==6*(i+1));assert(out[5+i]==15*(i+1));}
 mt_matmul_strided(out,a,b,2,3,5,3,1,0,1);
 for(int i=0;i<5;i++) assert(out[i]==6*(i+1));
 puts("session native tests passed");
}
