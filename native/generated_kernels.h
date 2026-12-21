/* Bridge between generated kernel metadata and native CPU/Metal dispatch.
 * Kernel table entries determine input slots and runtime launch parameters. */
#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <kernel_table.h>
static inline int mt_kernel_find(int kind,int width) {
    for(size_t i=0;i<sizeof(mt_kernel_entries)/sizeof(mt_kernel_entries[0]);++i)
        if(mt_kernel_entries[i].kind==kind && mt_kernel_entries[i].width==(kind==2?width:0)) return (int)i;
    return -1;
}
#ifndef MT_BACKEND_METAL
#include "generated_elementwise.h"
void mt_kernel_run(int64_t id, float *out, float **table, int64_t n, double eps);
static inline int mt_kernel_cpu(int kind,int width,int rows,double eps,float *x,float *y) {
    int i=mt_kernel_find(kind,width); if(i<0 || width<=0 || rows<=0) return -1;
    float one=1, divisor=(float)width, eps32=(float)eps;
    float *all[]={x,y,&one,&divisor,&eps32}, *table[5];
    for(int j=0;j<mt_kernel_entries[i].count;j++) table[j]=all[mt_kernel_entries[i].slots[j]];
    mt_kernel_run(mt_kernel_entries[i].id,x,table,kind==2?rows:width,eps);
    return 0;
}
#else
#include "metal_plan.h"
static inline int mt_kernel_register(MTMetalPlan *p,int kind,int width) {
    int i=mt_kernel_find(kind,width); if(i<0) return -1;
    char name[32]; snprintf(name,sizeof name,"k%d",mt_kernel_entries[i].id);
    return mt_plan_register(p,mt_kernel_source,name);
}
static inline int mt_kernel_metal(MTMetalPlan *p,int pipeline,int kind,int width,int rows,MTMetalBuffer *out,MTMetalBuffer *x,MTMetalBuffer *y,MTMetalBuffer *one,MTMetalBuffer *divisor,MTMetalBuffer *eps) {
    int i=mt_kernel_find(kind,width); if(i<0 || width<=0 || rows<=0 || pipeline<0) return -1;
    MTMetalBuffer *all[]={x,y,one,divisor,eps}, *table[5];
    size_t sizes[]={4*(size_t)width*rows,4*(size_t)width,4,4,4}, spans[5], offsets[5]={0};
    for(int j=0;j<mt_kernel_entries[i].count;j++){int k=mt_kernel_entries[i].slots[j];table[j]=all[k];spans[j]=sizes[k];}
    if(kind==2) return mt_plan_generated_rows(p,pipeline,out,table,offsets,spans,mt_kernel_entries[i].count,rows,width);
    return mt_plan_generated(p,pipeline,out,table,offsets,spans,mt_kernel_entries[i].count,width);
}
#endif
