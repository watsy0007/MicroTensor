#ifndef MT_ACTIVATION_EXTENDED_Q8_H
#define MT_ACTIVATION_EXTENDED_Q8_H
#include <stdint.h>
/* Caller-owned nonoverlapping arrays: q arrays n bytes, scales n/32 floats,
 * index n/32 bytes (255 means absent), outlier n/32 floats. No allocation.
 * On failure workspace/output must not be used. Weight payload must be valid Q8_0.
 * Matvec requires workspace produced by corresponding quantizer. */
int mt_dual_quantize(const float *, int64_t, int8_t *, float *, int8_t *, float *);
int mt_outlier_quantize(const float *, int64_t, int8_t *, float *, uint8_t *, float *);
int mt_dual_matvec(const uint8_t *, int64_t, const int8_t *, const float *, const int8_t *, const float *, int64_t, float *, int64_t);
int mt_outlier_matvec(const uint8_t *, int64_t, const int8_t *, const float *, const uint8_t *, const float *, int64_t, float *, int64_t);
/* Explicit SDOT entry points: return -2 if unavailable, -1 invalid arguments. */
int mt_extended_sdot_available(void);
int mt_dual_sdot(const uint8_t *, int64_t, const int8_t *, const float *, const int8_t *, const float *, int64_t, float *, int64_t);
int mt_outlier_sdot(const uint8_t *, int64_t, const int8_t *, const float *, const uint8_t *, const float *, int64_t, float *, int64_t);
int mt_dual_opt1(const uint8_t *, int64_t, const int8_t *, const float *, const int8_t *, const float *, int64_t, float *, int64_t);
int mt_dual_opt2(const uint8_t *, int64_t, const int8_t *, const float *, const int8_t *, const float *, int64_t, float *, int64_t);
int mt_dual_opt4(const uint8_t *, int64_t, const int8_t *, const float *, const int8_t *, const float *, int64_t, float *, int64_t);
int mt_outlier_branchless(const uint8_t *, int64_t, const int8_t *, const float *, const uint8_t *, const float *, int64_t, float *, int64_t);
#endif
