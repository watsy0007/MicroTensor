#include "metal_matvec.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <time.h>
#include <stdint.h>
static double now(void){struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec*1e-9;}
static uint32_t seed=42;
static float sample(void){seed=1664525u*seed+1013904223u; return (float)(seed>>8)/16777216.0f-0.5f;}
static int cmp(const void *a,const void *b){double x=*(const double*)a,y=*(const double*)b;return (x>y)-(x<y);}
static int run(MTMetal *c,unsigned m,unsigned n){
 MTMetalBuffer *w=mt_metal_buffer_alloc(c,(size_t)m*n*4),*x=mt_metal_buffer_alloc(c,(size_t)n*4),*y=mt_metal_buffer_alloc(c,(size_t)m*4);
 double *ref=malloc(m*sizeof *ref); int rc=1;
 if(!w||!x||!y||!ref) goto done;
 float *wp=mt_metal_buffer_data(w),*xp=mt_metal_buffer_data(x),*yp=mt_metal_buffer_data(y);
 for(size_t i=0;i<(size_t)m*n;++i) wp[i]=sample();
 for(unsigned j=0;j<n;++j) xp[j]=sample();
 for(unsigned i=0;i<m;++i){double s=0;for(unsigned j=0;j<n;++j)s+=(double)wp[(size_t)i*n+j]*xp[j];ref[i]=s;}
 for(unsigned v=0;v<2;++v){
  for(unsigned i=0;i<m;++i)yp[i]=NAN;
  if(mt_metal_matvec(c,w,x,y,m,n,v,1))goto done;
  double err=0,norm=0,maxerr=0;
  for(unsigned i=0;i<m;++i){double e=fabs(yp[i]-ref[i]);if(!isfinite(e)||e>0.002+0.0002*fabs(ref[i]))goto done;err+=e*e;norm+=ref[i]*ref[i];maxerr=fmax(maxerr,e);}
  printf("PASS m=%u n=%u v=%u rel_l2=%.8g max_abs=%.8g\n",m,n,v,sqrt(err/fmax(norm,1e-30)),maxerr);
  for(unsigned batch=1;batch<=10;batch+=9){double t[7];for(int k=0;k<7;++k){double a=now();if(mt_metal_matvec(c,w,x,y,m,n,v,batch))goto done;t[k]=(now()-a)/batch;}qsort(t,7,sizeof(double),cmp);printf("BENCH m=%u n=%u v=%u batch=%u median_us=%.3f weight_GB_s=%.3f\n",m,n,v,batch,t[3]*1e6,(double)m*n*4/t[3]/1e9);}
 }
 rc=0;
 done: free(ref);mt_metal_buffer_free(y);mt_metal_buffer_free(x);mt_metal_buffer_free(w);return rc;
}
int main(void){MTMetal *c=mt_metal_create();if(!c)return 1;unsigned shapes[][2]={{1,1},{33,65},{896,896},{1024,1024},{3072,1024},{1024,3072},{8192,1024}};int rc=0;for(size_t i=0;i<sizeof shapes/sizeof shapes[0];++i)if(run(c,shapes[i][0],shapes[i][1])){fprintf(stderr,"FAIL shape %u x %u\n",shapes[i][0],shapes[i][1]);rc=1;break;}mt_metal_destroy(c);if(!rc)puts("M5.2.1 MATVEC: PASS");return rc;}
