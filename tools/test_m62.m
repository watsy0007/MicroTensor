#include "../native/metal_plan.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <assert.h>
int main(void){
 FILE *f=fopen("build/generated/m62.metal","rb"); assert(f); assert(!fseek(f,0,SEEK_END)); long len=ftell(f); assert(len>0); rewind(f); char *src=calloc((size_t)len+1,1); assert(src); assert(fread(src,1,len,f)==(size_t)len); fclose(f);
 MTMetal *c=mt_metal_create(); assert(c); MTMetalPlan *p=mt_plan_create(c); assert(p);
 int k=mt_plan_register(p,src,"k0"); assert(k>=0); free(src);
 unsigned sizes[]={1,32,128,1024,4096,4097,65536,262144,1048576};
 for(unsigned j=0;j<sizeof sizes/sizeof sizes[0];j++){
 unsigned n=sizes[j]; size_t bytes=(size_t)n*4; MTMetalBuffer *a[3],*out=mt_metal_buffer_alloc(c,bytes); assert(out);
 size_t offsets[]={0,0,0},spans[]={bytes,bytes,bytes};
 for(unsigned q=0;q<3;q++){a[q]=mt_metal_buffer_alloc(c,bytes);assert(a[q]);float *v=mt_metal_buffer_data(a[q]);for(unsigned i=0;i<n;i++)v[i]=(float)((i+q)%17)/8;}
 for(unsigned r=0;r<3;r++){assert(!mt_plan_begin(p));assert(!mt_plan_generated(p,k,out,a,offsets,spans,3,n));assert(!mt_plan_end(p));float *v=mt_metal_buffer_data(out),*x=mt_metal_buffer_data(a[0]),*y=mt_metal_buffer_data(a[1]),*z=mt_metal_buffer_data(a[2]);for(unsigned i=0;i<n;i++)assert(fabsf(v[i]-(x[i]*y[i]+z[i]))<1e-6f);}
 for(unsigned q=0;q<3;q++)mt_metal_buffer_free(a[q]);mt_metal_buffer_free(out);printf("OK generated k0 n=%u\n",n);
 }
 mt_plan_free(p);mt_metal_destroy(c);puts("M6.2 METAL SMOKE: PASS");return 0;
}
