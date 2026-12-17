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

/* x has width elements; y has rows elements. Buffers must not overlap.
 * Validate all dimensions before touching output. */
static int valid_matvec(const uint8_t *w, int64_t bytes, const float *x,
                        int64_t width, float *y, int64_t rows, int64_t rb) {
    return w && x && y && x != y && width > 0 && rows > 0 && rb > 0 &&
        bytes > 0 && bytes % rb == 0 && bytes / rb == rows &&
        (uint64_t)bytes <= SIZE_MAX && (uint64_t)width <= SIZE_MAX / sizeof(float) &&
        (uint64_t)rows <= SIZE_MAX / sizeof(float);
}
int mt_q8_matvec(const uint8_t *w, int64_t bytes, const float *x,
                 int64_t width, float *y, int64_t rows) {
    if (width <= 0 || width % 32 || width / 32 > INT64_MAX / 34) return -1;
    int64_t rb = width / 32 * 34;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t b = 0; b < width / 32; ++b) {
            const uint8_t *p = w + r * rb + b * 34;
            float d = mt_fp16_to_f32((uint16_t)(p[0] | ((unsigned)p[1] << 8)));
            float dot = 0;
            for (int j = 0; j < 32; ++j) {
                int q = p[2+j];
                dot += (float)(q < 128 ? q : q-256) * x[b*32+j];
            }
            sum += d * dot;
        }
        y[r] = sum;
    }
    return 0;
}
int mt_f32_matvec(const uint8_t *w, int64_t bytes, const float *x,
                  int64_t width, float *y, int64_t rows) {
    if (width <= 0 || width > INT64_MAX / 4) return -1;
    int64_t rb = width * 4;
    if (!valid_matvec(w, bytes, x, width, y, rows, rb)) return -1;
    for (int64_t r = 0; r < rows; ++r) {
        float sum = 0;
        for (int64_t j = 0; j < width; ++j) {
            const uint8_t *p = w + r*rb + j*4;
            uint32_t u = (uint32_t)p[0] | ((uint32_t)p[1]<<8) |
                         ((uint32_t)p[2]<<16) | ((uint32_t)p[3]<<24);
            float v;
            memcpy(&v, &u, 4);
            sum += v * x[j];
        }
        y[r] = sum;
    }
    return 0;
}
