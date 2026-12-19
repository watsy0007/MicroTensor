#include "metal_ops.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static int test(MTMetal*c,unsigned r,unsigned n,unsigned op,unsigned pos){
 size_t count=(size_t)r*n; MTMetalBuffer*x=mt_metal_buffer_alloc(c,count*4),*a=mt_metal_buffer_alloc(c,count*4),*y=mt_metal_buffer_alloc(c,count*4);int ok=0;
 if(!x||!a||!y)goto done;
 float *xp=mt_metal_buffer_data(x),*ap=mt_metal_buffer_data(a),*yp=mt_metal_buffer_data(y);for(size_t i=0;i<count;i++){xp[i]=(float)sin(i*.17);ap[i]=(float)(.8+.2*cos(i*.13));yp[i]=NAN;}
 float param=op==MT_ROPE?1000000.f:1e-5f;
 if(mt_metal_op(c,op,x,a,y,r,n,pos,param))goto done;
 double max=0,err=0,norm=0;
 for(unsigned row=0;row<r;row++){double ss=0;for(unsigned j=0;j<n;j++){double v=xp[(size_t)row*n+j];ss+=v*v;}for(unsigned j=0;j<n;j++){size_t i=(size_t)row*n+j;double v=xp[i],ref=0;
 switch(op){case MT_RMS:ref=v*ap[j]/sqrt(ss/n+param);break;case MT_ROPE:{unsigned h=n/2,k=j%h;double t=pos*pow(param,-2.0*k/n),u=xp[(size_t)row*n+k],w=xp[(size_t)row*n+k+h];ref=j<h?u*cos(t)-w*sin(t):u*sin(t)+w*cos(t);break;}case MT_SILU:ref=v/(1+exp(-v))*ap[i];break;case MT_RESIDUAL:ref=v+ap[i];break;}
 double d=fabs(yp[i]-ref);if(!isfinite(d))goto done;if(d>max)max=d;err+=d*d;norm+=ref*ref;}}
 double rel=sqrt(err/fmax(norm,1e-30));ok=max<0.002&&rel<0.0005;printf("%s op=%u rows=%u cols=%u pos=%u max_abs=%.8g rel_l2=%.8g\n",ok?"PASS":"FAIL",op,r,n,pos,max,rel);
 done:mt_metal_buffer_free(y);mt_metal_buffer_free(a);mt_metal_buffer_free(x);return ok;
}
int main(void){MTMetal*c=mt_metal_create();if(!c)return 1;unsigned passed=0,total=0;unsigned dims[][2]={{1,2},{3,66},{4,128},{1,896},{2,1024},{1,3072}};for(unsigned i=0;i<6;i++)for(unsigned op=0;op<4;op++){passed+=test(c,dims[i][0],dims[i][1],op,0);total++;if(op==MT_ROPE){passed+=test(c,dims[i][0],dims[i][1],op,127);total++;passed+=test(c,dims[i][0],dims[i][1],op,1023);total++;}}mt_metal_destroy(c);printf("M5.2.4 OPS: %u/%u %s\n",passed,total,passed==total?"PASS":"FAIL");return passed!=total;}
