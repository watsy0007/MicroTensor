#ifndef MT_METAL_OPS_H
#define MT_METAL_OPS_H
#include "metal_runtime.h"
/* Separate buffers; RoPE uses split-half layout, one head per row. */
enum { MT_RMS, MT_ROPE, MT_SILU, MT_RESIDUAL };
int mt_metal_op(MTMetal *, unsigned op, MTMetalBuffer *x, MTMetalBuffer *a, MTMetalBuffer *y, unsigned rows, unsigned cols, unsigned pos, float param);
#endif
