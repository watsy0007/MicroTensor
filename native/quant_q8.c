#include "quant_q8.h"
#include <math.h>
#include <stddef.h>
float mt_fp16_to_f32(uint16_t h) {
    unsigned e = (h >> 10) & 31u, m = h & 1023u;
    float x;
    if (e == 0) x = ldexpf((float)m, -24);
    else if (e == 31) x = m ? NAN : INFINITY;
    else x = ldexpf((float)(1024u + m), (int)e - 25);
    return (h & 0x8000u) ? -x : x;
}
/* Caller owns non-overlapping buffers of the declared sizes. */
int mt_q8_dequant(const uint8_t *src, int64_t bytes, float *dst, int64_t count) {
    if (count < 0 || bytes < 0 || count % 32 || bytes % 34 || bytes / 34 != count / 32) return -1;
    if (count == 0) return 0;
    if (!src || !dst || (uint64_t)count > SIZE_MAX / sizeof(float) || (uint64_t)bytes > SIZE_MAX) return -1;
    for (int64_t b = 0; b < count / 32; ++b) {
        const uint8_t *p = src + b * 34;
        float d = mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1] << 8)));
        for (int j = 0; j < 32; ++j) {
            int q = p[2+j];
            dst[b*32+j] = d * (float)(q < 128 ? q : q - 256);
        }
    }
    return 0;
}

#include <string.h>
_Static_assert(sizeof(float) == 4, "requires binary32 float");
/* Decode little-endian binary32 without alignment or aliasing assumptions. */
int mt_f32_read(const uint8_t *src, int64_t bytes, float *dst, int64_t count) {
    if (count < 0 || bytes < 0 || bytes % 4 || bytes / 4 != count) return -1;
    if (!count) return 0;
    if (!src || !dst || (uint64_t)bytes > SIZE_MAX) return -1;
    for (int64_t i = 0; i < count; ++i) {
        const uint8_t *p = src + i*4;
        uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1]<<8) |
                     ((uint32_t)p[2]<<16) | ((uint32_t)p[3]<<24);
        memcpy(dst+i, &u, 4);
    }
    return 0;
}
