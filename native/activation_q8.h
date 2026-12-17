#ifndef MT_ACTIVATION_Q8_H
#define MT_ACTIVATION_Q8_H
#include <stdint.h>
/* Caller-owned, nonoverlapping arrays: width int8 values and width/32 floats.
 * All inputs finite; width positive and divisible by 32. No allocations. */
int mt_activation_quantize(const float *, int64_t, int8_t *, float *);
int mt_activation_sdot_available(void);
/* mode 0: integer reference; mode 1: SDOT (explicit opt-in).
 * Workspace must come from quantizer; weights are GGUF Q8_0 bytes. */
int mt_activation_matvec(int, const uint8_t *, int64_t, const int8_t *, const float *, int64_t, float *, int64_t);
/* Experimental modes: 0 scalar, 1 SDOT, 2 vec1, 3 vec2, 4 vec4, 5 vec2 hardware scale. */
int mt_activation_kernel_available(int);
int mt_activation_matvec_kernel(int, const uint8_t *, int64_t, const int8_t *, const float *, int64_t, float *, int64_t);
uint64_t mt_activation_stream(const uint8_t *, int64_t);
#endif
