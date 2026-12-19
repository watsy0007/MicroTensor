#include "../native/metal_plan.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <assert.h>
#include <time.h>
#include <string.h>
static double now(void){struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
static float ref(unsigned k,unsigned i,float **a){
 switch(k){
 case 0:return a[0][i]*a[1][i]+a[2][i];
 case 1:return (a[0][i]+a[1][i%3])*a[2][0];
 case 2:{unsigned map[]={0,3,1,4,2,5};return a[0][map[i]]*a[1][0];}
 case 3:return a[0][i]+a[1][0];
 case 4:return 2*a[0][i];
 case 5:return a[0][i]*a[0][i]+a[0][i];
 case 6:return a[0][i]/(a[1][0]+expf(-a[0][i]))*a[2][i];
 case 7:return expf(a[0][i]-a[1][i/3]);
 case 8:return a[0][i]/a[1][i/3];
 case 9:return a[0][i]*a[0][i];
 case 10:return a[0][i%3]*(a[1][i]/sqrtf(a[2][i/3]/a[3][0]+a[4][0]));
 default:abort();}}
static void run(MTMetal*c,MTMetalPlan*p,int id,unsigned k,unsigned n,int bench){
 unsigned counts[]={3,3,2,2,1,1,3,2,2,1,5}; unsigned count=counts[k];
 unsigned lengths[5]={n,n,n,n,n};
 if(k==1){lengths[1]=3;lengths[2]=1;} if(k==2){lengths[0]=6;lengths[1]=1;}
 if(k==3||k==6)lengths[1]=1;
 if(k==7||k==8)lengths[1]=2;
 if(k==10){lengths[0]=3;lengths[2]=2;lengths[3]=lengths[4]=1;}
 MTMetalBuffer *a[5],*out=mt_metal_buffer_alloc(c,(size_t)(n+1)*4);assert(out);
 size_t offsets[5]={0},spans[5]={0};float *x[5];
 if(k==3)offsets[0]=16;
 for(unsigned j=0;j<count;j++){spans[j]=(size_t)lengths[j]*4;a[j]=mt_metal_buffer_alloc(c,offsets[j]+spans[j]);assert(a[j]);float *base=mt_metal_buffer_data(a[j]);for(unsigned t=0;t<offsets[j]/4;t++)base[t]=-999; x[j]=base+offsets[j]/4;for(unsigned i=0;i<lengths[j];i++)x[j][i]=0.25f+(float)((i+3*j)%17)/8;}
 if(k==6)x[1][0]=1;
 float *y=mt_metal_buffer_data(out); y[n]=-12345;
 for(unsigned r=0;r<3;r++){for(unsigned i=0;i<n;i++)y[i]=NAN;assert(!mt_plan_begin(p));assert(!mt_plan_generated(p,id,out,a,offsets,spans,count,n));assert(!mt_plan_end(p));double err=0,norm=0;float mx=0;for(unsigned i=0;i<n;i++){float v=ref(k,i,x),d=fabsf(y[i]-v);assert(isfinite(y[i]));err+=(double)d*d;norm+=(double)v*v;mx=fmaxf(mx,d);assert(d<=1e-5f*(1+fabsf(v)));}assert(sqrt(err/fmax(norm,1e-30))<=1e-5);assert(y[n]==-12345);if(r==2)printf("OK k%u n=%u rel_l2=%.3g max_abs=%.3g\n",k,n,sqrt(err/fmax(norm,1e-30)),mx);}
 if(bench){double t=now();for(unsigned r=0;r<20;r++){assert(!mt_plan_begin(p));assert(!mt_plan_generated(p,id,out,a,offsets,spans,count,n));assert(!mt_plan_end(p));}printf("BENCH k%u n=%u sync_us=%.3f\n",k,n,(now()-t)*1e6/20);}
 for(unsigned j=0;j<count;j++)mt_metal_buffer_free(a[j]);mt_metal_buffer_free(out);
}
int main(int argc,char **argv){int bench=argc>1&&!strcmp(argv[1],"--bench");FILE*f=fopen("build/generated/m62.metal","rb");assert(f);assert(!fseek(f,0,SEEK_END));long len=ftell(f);assert(len>0);rewind(f);char*src=calloc((size_t)len+1,1);assert(src);assert(fread(src,1,len,f)==(size_t)len);fclose(f);MTMetal*c=mt_metal_create();assert(c);MTMetalPlan*p=mt_plan_create(c);assert(p);int ids[11];for(unsigned k=0;k<11;k++){char name[16];snprintf(name,sizeof name,"k%u",k);ids[k]=mt_plan_register(p,src,name);assert(ids[k]>=0);}free(src);
 unsigned sizes[]={1,32,128,1024,4096,4097,65536,262144,1048576};unsigned cases=0;
 for(unsigned k=0;k<11;k++){if(k==0||k==4||k==5||k==6||k==9){for(unsigned j=0;j<sizeof sizes/sizeof sizes[0];j++){run(c,p,ids[k],k,sizes[j],bench);cases++;}}else{run(c,p,ids[k],k,k==3?8:6,bench);cases++;}}
 mt_plan_free(p);mt_metal_destroy(c);printf("M6.2 METAL ALL: %u/%u PASS\n",cases,cases);return 0;}
