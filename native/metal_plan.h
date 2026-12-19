#pragma once
#include "metal_runtime.h"
typedef struct MTMetalPlan MTMetalPlan;
MTMetalPlan *mt_plan_create(MTMetal *c);
void mt_plan_abort(MTMetalPlan*p);
void mt_plan_free(MTMetalPlan*p);
int mt_plan_begin(MTMetalPlan*p);
int mt_plan_end(MTMetalPlan*p);
int mt_plan_matvec(MTMetalPlan*p,MTMetalBuffer*w,MTMetalBuffer*x,MTMetalBuffer*y,unsigned m,unsigned n,unsigned v);
int mt_plan_op(MTMetalPlan*p,unsigned op,MTMetalBuffer*x,MTMetalBuffer*a,MTMetalBuffer*y,unsigned rows,unsigned cols,unsigned pos,float param);
int mt_plan_copy(MTMetalPlan*p,MTMetalBuffer*src,MTMetalBuffer*dst,size_t offset,size_t n);
int mt_plan_attention(MTMetalPlan*p,MTMetalBuffer*q,MTMetalBuffer*k,MTMetalBuffer*v,MTMetalBuffer*s,MTMetalBuffer*y,unsigned h,unsigned kh,unsigned d,unsigned len);

int mt_plan_matvec_at(MTMetalPlan*p,MTMetalBuffer*w,size_t start,MTMetalBuffer*x,MTMetalBuffer*y,unsigned m,unsigned n,unsigned v);
int mt_plan_copy_at(MTMetalPlan*p,MTMetalBuffer*src,size_t start,MTMetalBuffer*dst,size_t offset,size_t n);
