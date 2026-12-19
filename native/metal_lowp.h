#ifndef MT_METAL_LOWP_H
#define MT_METAL_LOWP_H
#include "metal_runtime.h"
/* Formats: 0=FP32, 1=FP16, 2=GGUF Q8_0. FP32 input/output. */
int mt_metal_lowp(MTMetal *, MTMetalBuffer *, MTMetalBuffer *, MTMetalBuffer *, unsigned rows, unsigned cols, unsigned variant, unsigned repeats);
#endif
