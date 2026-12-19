#include "metal_plan.h"
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#define CHECK(x) do { if(!(x)){fprintf(stderr,"FAIL line %d\n",__LINE__);exit(1);} }while(0)
int main(void){
 MTMetal*c=mt_metal_create();CHECK(c);MTMetalPlan*p=mt_plan_create(c);CHECK(p);
 MTMetalBuffer*b[9];for(int i=0;i<9;i++){b[i]=mt_metal_buffer_alloc(c,64);CHECK(b[i]);}
 float*w=mt_metal_buffer_data(b[0]),*x=mt_metal_buffer_data(b[1]);w[0]=1;w[1]=0;w[2]=0;w[3]=1;x[0]=2;x[1]=3;
 for(unsigned t=0;t<2;t++){
 CHECK(!mt_plan_begin(p));CHECK(!mt_plan_matvec(p,b[0],b[1],b[2],2,2,0));
 CHECK(!mt_plan_op(p,3,b[2],b[1],b[3],1,2,0,0));
 CHECK(!mt_plan_copy(p,b[2],b[4],t*8,8));CHECK(!mt_plan_copy(p,b[3],b[5],t*8,8));
 CHECK(!mt_plan_attention(p,b[2],b[4],b[5],b[6],b[7],1,1,2,t+1));CHECK(!mt_plan_end(p));
 float*y=mt_metal_buffer_data(b[7]);CHECK(fabsf(y[0]-4)<1e-5f&&fabsf(y[1]-6)<1e-5f);}
 puts("CHAIN AND KV APPEND: PASS");
 CHECK(!mt_plan_begin(p));CHECK(!mt_plan_op(p,3,b[1],b[1],b[8],1,2,0,0));CHECK(mt_plan_matvec(p,b[0],b[1],b[2],100,2,0)!=0);CHECK(mt_plan_end(p)!=0);
 CHECK(!mt_plan_begin(p));CHECK(!mt_plan_op(p,3,b[1],b[1],b[8],1,2,0,0));CHECK(!mt_plan_end(p));float*y=mt_metal_buffer_data(b[8]);CHECK(y[0]==4&&y[1]==6);puts("ERROR RECOVERY: PASS");
 mt_plan_free(p);for(int i=0;i<9;i++)mt_metal_buffer_free(b[i]);mt_metal_destroy(c);puts("M5.3 PLAN CORE: PASS");return 0;
}
