#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
#include <time.h>
#include "../build/generated/m63_ids.h"
#ifdef METAL
#include "../native/metal_plan.h"
#else
void mt_m61_run(int64_t,float*,float**,int64_t);
#endif
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
int main(int argc,char**argv){
 unsigned ds[]={1,7,31,32,33,128,512,1024,4096,4097,16384}; unsigned cases=0; int bench=argc>1&&!strcmp(argv[1],"--bench");
#ifdef METAL
 FILE*f=fopen("build/generated/m63.metal","rb");assert(f);assert(!fseek(f,0,SEEK_END));long len=ftell(f);assert(len>0);rewind(f);char*src=calloc(len+1,1);assert(src);assert(fread(src,1,len,f)==(size_t)len);fclose(f);
 MTMetal*c=mt_metal_create();assert(c);MTMetalPlan*p=mt_plan_create(c);assert(p);
#endif
 for(unsigned k=0;k<11;k++)for(unsigned mode=0;mode<5;mode++){
 unsigned d=ds[k],rows=8,id=kernel_ids[k*5+mode];size_t bytes=(size_t)rows*d*4;
#ifdef METAL
 char name[32];snprintf(name,sizeof name,"k%u",id);int pipeline=mt_plan_register(p,src,name);assert(pipeline>=0);
 MTMetalBuffer *a=mt_metal_buffer_alloc(c,bytes),*b=mt_metal_buffer_alloc(c,d*4),*o=mt_metal_buffer_alloc(c,(rows+1)*4);assert(a&&b&&o);
 float*x=mt_metal_buffer_data(a),*z=mt_metal_buffer_data(b),*y=mt_metal_buffer_data(o);MTMetalBuffer*inputs[]={a,b};size_t offsets[]={0,0},spans[]={bytes,d*4};
#else
 float*x=malloc(bytes),*z=malloc(d*4),*y=malloc((rows+1)*4);assert(x&&z&&y);float*inputs[]={x,z};
#endif
 for(unsigned i=0;i<rows*d;i++)x[i]=((int)(i%31)-15)*0.125f;for(unsigned j=0;j<d;j++)z[j]=(j%7)*0.0625f;
 y[rows]=-12345;double t=now();unsigned reps=bench?20:3;
 for(unsigned r=0;r<reps;r++){
 for(unsigned i=0;i<rows;i++)y[i]=NAN;
#ifdef METAL
 assert(!mt_plan_begin(p));assert(!mt_plan_generated_reduce(p,pipeline,o,inputs,offsets,spans,mode==4?2:1,rows));assert(!mt_plan_end(p));
#else
 mt_m61_run(id,y,inputs,rows);
#endif
 for(unsigned i=0;i<rows;i++){double ref=mode==1?-INFINITY:0;for(unsigned j=0;j<d;j++){double v=x[mode==3?j*rows+i:i*d+j];if(mode==2)v*=v;if(mode==4)v+=z[j];ref=mode==1?fmax(ref,v):ref+v;}assert(isfinite(y[i]));assert(fabs(y[i]-ref)<=1e-5*(1+fabs(ref)));}assert(y[rows]==-12345);
 }
 printf("OK mode=%u d=%u rows=%u",mode,d,rows);if(bench)printf(" checked_us=%.3f",(now()-t)*1e6/reps);puts("");cases++;
#ifdef METAL
 mt_metal_buffer_free(a);mt_metal_buffer_free(b);mt_metal_buffer_free(o);
#else
 free(x);free(z);free(y);
#endif
 }
#ifdef METAL
 free(src);mt_plan_free(p);mt_metal_destroy(c);
#endif
 printf("M6.3 REDUCTION: %u/55 PASS\n",cases);return cases!=55;
}
