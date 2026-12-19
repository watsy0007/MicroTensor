#ifndef MT_METAL_MATVEC_H
#define MT_METAL_MATVEC_H
#include "metal_runtime.h"
/* Synchronous FP32 row-major matvec. Buffers must be distinct. */
int mt_metal_matvec(MTMetal *, MTMetalBuffer *, MTMetalBuffer *, MTMetalBuffer *, unsigned rows, unsigned cols, unsigned variant, unsigned repeats);
#endif
