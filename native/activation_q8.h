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
#endif
