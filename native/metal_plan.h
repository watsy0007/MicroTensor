/* Metal pipeline registry and command-buffer encoding. The context must outlive
 * the plan. Begin/end delimit a synchronous submission; abort discards pending work. */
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
/* Register only trusted generated MSL, before begin. Returns pipeline index. */
int mt_plan_register(MTMetalPlan *p, const char *source, const char *name);
/* Caller supplies validated input byte spans, including view offsets. No aliasing. */
int mt_plan_generated(MTMetalPlan *p, unsigned id, MTMetalBuffer *out, MTMetalBuffer **inputs, const size_t *offsets, const size_t *spans, unsigned count, unsigned n);

/* One SIMD group per output row; caller validates reduction layout. */
int mt_plan_generated_reduce(MTMetalPlan *p, unsigned id, MTMetalBuffer *out, MTMetalBuffer **inputs, const size_t *offsets, const size_t *spans, unsigned count, unsigned n);

int mt_plan_generated_rows(MTMetalPlan*,unsigned,MTMetalBuffer*,MTMetalBuffer**,const size_t*,const size_t*,unsigned,unsigned,unsigned);

#include <stdint.h>
int64_t mt_plan_profile(MTMetalPlan*, unsigned field);

int mt_plan_enable_ffn(MTMetalPlan *p);
int mt_plan_project8(MTMetalPlan *p, MTMetalBuffer *w, size_t start,
                     MTMetalBuffer *x, MTMetalBuffer *y, unsigned n, unsigned k, unsigned v);
