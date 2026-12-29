#include "session.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

/* Exercise transposed inputs, padding, short K and both tile tails. */
static void backward(int m, int k, int n, int pad) {
    int ac = m + pad, br = n + pad;
    float a[k*ac], b[k*br], out[m*n], expected[m*n];
    for (int i = 0; i < k*ac; ++i) a[i] = (i%37 - 18) / 13.0f;
    for (int i = 0; i < k*br; ++i) b[i] = (i%23 - 11) / 17.0f;
    for (int i = 0; i < m; ++i)
        for (int j = 0; j < n; ++j) {
            float sum = 0;
            for (int t = 0; t < k; ++t) sum += a[t*ac+i] * b[t*br+j];
            expected[i*n+j] = sum;
        }
    mt_matmul_strided(out,a,b,m,k,n,1,ac,br,1);
    assert(memcmp(out,expected,sizeof out) == 0);
}

int main(void) {
 for (int m = 7; m <= 17; ++m)
     for (int n = 7; n <= 17; ++n)
         for (int k = 7; k <= 9; ++k) backward(m,k,n,3);
 backward(784,100,128,0);
 backward(784,100,10,0);
 backward(128,100,10,0);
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
