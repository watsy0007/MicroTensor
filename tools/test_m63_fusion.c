#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
#include <time.h>
#ifdef METAL
#include "../native/metal_plan.h"
#else
void mt_m61_run(int64_t,float*,float**,int64_t);
#endif
static double now(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
static void ref(float*y,float*x,float*w,unsigned rows,unsigned d,float eps){for(unsigned i=0;i<rows;i++){double s=0;for(unsigned j=0;j<d;j++){double v=x[i*d+j];s+=v*v;}double k=sqrt(s/d+eps);for(unsigned j=0;j<d;j++)y[i*d+j]=(float)(w[j]*(x[i*d+j]/k));}}
static void check(float*y,float*r,unsigned n){double s=0,t=0,m=0;for(unsigned i=0;i<n;i++){assert(isfinite(y[i]));double e=y[i]-r[i];s+=e*e;t+=(double)r[i]*r[i];m=fmax(m,fabs(e));}if (!(sqrt(s/fmax(t,1e-30))<=1e-5)) fprintf(stderr,"relative_l2=%g max_abs=%g n=%u\n",sqrt(s/fmax(t,1e-30)),m,n);assert(sqrt(s/fmax(t,1e-30))<=1e-5);assert(m<=1e-4);assert(y[n]==-12345);}
int main(int argc,char**argv){unsigned ds[]={1,31,32,33,128,512,1024,4096,4097,16384},rs[]={1,8,32,128};int bench=argc>1&&!strcmp(argv[1],"--bench");unsigned cases=0;
#ifdef METAL
 FILE*f=fopen("build/generated/m63-fusion.metal","rb");assert(f);assert(!fseek(f,0,SEEK_END));long len=ftell(f);assert(len>0);rewind(f);char*src=calloc(len+1,1);assert(src&&fread(src,1,len,f)==(size_t)len);fclose(f);MTMetal*c=mt_metal_create();assert(c);MTMetalPlan*p=mt_plan_create(c);assert(p);
#endif
 for(unsigned k=0;k<10;k++){
#ifdef METAL
 char name[32];snprintf(name,sizeof name,"k%u",k);int id=mt_plan_register(p,src,name);assert(id>=0);
#endif
 for(unsigned h=0;h<4;h++){unsigned d=ds[k],rows=rs[h],n=d*rows;size_t bytes=n*4;float eps=1e-5f,den=d;float*r=malloc(bytes);assert(r);
#ifdef METAL
 MTMetalBuffer*a=mt_metal_buffer_alloc(c,bytes),*b=mt_metal_buffer_alloc(c,d*4),*dc=mt_metal_buffer_alloc(c,4),*ec=mt_metal_buffer_alloc(c,4),*o=mt_metal_buffer_alloc(c,bytes+4);assert(a&&b&&dc&&ec&&o);float*x=mt_metal_buffer_data(a),*w=mt_metal_buffer_data(b),*y=mt_metal_buffer_data(o);*(float*)mt_metal_buffer_data(dc)=den;*(float*)mt_metal_buffer_data(ec)=eps;MTMetalBuffer*inputs[]={a,b,dc,ec};size_t offsets[]={0,0,0,0},spans[]={bytes,d*4,4,4};
#else
 float*x=malloc(bytes),*w=malloc(d*4),*y=malloc(bytes+4);assert(x&&w&&y);float*inputs[]={x,w,&den,&eps};
#endif
 for(unsigned i=0;i<n;i++)x[i]=((int)(i%101)-50)*0.03125f;for(unsigned j=0;j<d;j++)w[j]=0.5f+(j%17)*0.0625f;ref(r,x,w,rows,d,eps);y[n]=-12345;
 fprintf(stderr,"CHECK rows=%u d=%u\n",rows,d);
 for(unsigned mode=0;mode<
#ifdef METAL
 2
#else
 1
#endif
 ;mode++){double elapsed=0;unsigned reps=bench?30:3;for(unsigned rep=0;rep<reps+3;rep++){for(unsigned i=0;i<n;i++)y[i]=NAN;double t=now();
#ifdef METAL
 assert(!mt_plan_begin(p));if(mode)assert(!mt_plan_op(p,0,a,b,o,rows,d,0,eps));else assert(!mt_plan_generated_rows(p,id,o,inputs,offsets,spans,4,rows,d));assert(!mt_plan_end(p));
#else
 mt_m61_run(k,y,inputs,rows);
#endif
 double dt=now()-t;if(rep>=3)elapsed+=dt;check(y,r,n);}printf("OK %s rows=%u d=%u",mode?"native":"generated",rows,d);if(bench)printf(" warm_us=%.3f",elapsed*1e6/reps);puts("");}cases++;
#ifdef METAL
 mt_metal_buffer_free(a);mt_metal_buffer_free(b);mt_metal_buffer_free(dc);mt_metal_buffer_free(ec);mt_metal_buffer_free(o);
#else
 free(x);free(w);free(y);
#endif
 free(r);}}
#ifdef METAL
 free(src);mt_plan_free(p);mt_metal_destroy(c);
#endif
 printf("M6.3 ROW FUSION: %u/40 PASS\n",cases);return cases!=40;}
