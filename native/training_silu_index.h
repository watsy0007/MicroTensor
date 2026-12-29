#pragma once
#include <stddef.h>
#include <stdint.h>

// The indexed table starts with a tag, then absolute word offsets for each
// 1024 consecutive FP32 bit patterns, then one packed word per exception.
// The last offset is the end of the table. Keep in sync with the Metal lookup.
#define MT_SILU_INDEX_TAG 0x53494c31u
enum {
    MT_SILU_FIRST = 0x32800000, MT_SILU_END = 0x42a00000,
    MT_SILU_SIDE = (MT_SILU_END - MT_SILU_FIRST) >> 10,
    MT_SILU_BUCKETS = 2 * MT_SILU_SIDE,
    MT_SILU_HEADER = MT_SILU_BUCKETS + 2,
    MT_SILU_LIMIT = 1 << 21
};

// Insert keys in increasing unsigned order. Each correction is a signed
// difference in FP32 bit patterns, biased by 1024 to occupy eleven bits.
static inline int mt_silu_pack(uint32_t *index, uint32_t key, int64_t de, int64_t dh,
                               uint32_t *word) {
    uint32_t mag = key & 0x7fffffffu;
    if (mag < MT_SILU_FIRST || mag >= MT_SILU_END ||
        de < -1024 || de > 1023 || dh < -1024 || dh > 1023) return 0;
    uint32_t bucket = ((mag - MT_SILU_FIRST) >> 10) + (key >> 31) * MT_SILU_SIDE;
    index[2 + bucket]++;
    *word = (key << 22) | ((uint32_t)(de + 1024) << 11) | (uint32_t)(dh + 1024);
    return 1;
}

static inline void mt_silu_index_finish(uint32_t *index) {
    index[0] = MT_SILU_INDEX_TAG;
    index[1] = MT_SILU_HEADER;
    for (size_t i = 2; i < MT_SILU_HEADER; ++i) index[i] += index[i-1];
}

static inline int mt_silu_index_valid(const uint32_t *index, size_t words) {
    if (words < MT_SILU_HEADER || words > MT_SILU_HEADER + MT_SILU_LIMIT ||
        index[0] != MT_SILU_INDEX_TAG || index[1] != MT_SILU_HEADER ||
        index[MT_SILU_HEADER-1] != words) return 0;
    for (size_t i = 2; i < MT_SILU_HEADER; ++i)
        if (index[i] < index[i-1] || index[i] - index[i-1] > 1024) return 0;
    return 1;
}
