#ifndef MT_TRAINING_MATMUL_H
#define MT_TRAINING_MATMUL_H

// Appended to metal_training.metal and compiled as C for the CPU parity test.
#ifdef __METAL_VERSION__
typedef uint MTMatIndex;
#define MT_DEVICE device
#define MT_CONSTANT constant
#else
#include <stdint.h>
typedef uint32_t MTMatIndex;
#define MT_DEVICE
#define MT_CONSTANT const
#endif

enum { MTMatMaxRank = 8 };
typedef struct {
    MTMatIndex a, b, out, rank, k, batches;
    MTMatIndex dims[MTMatMaxRank], sa[MTMatMaxRank], sb[MTMatMaxRank];
} MTTrainingMatmul;

#ifndef __METAL_VERSION__
// Offsets, strides and capacity are FP32 elements. Bound all products before
// narrowing to shader indices. Inputs may overlap or broadcast, output may not.
static inline int mt_training_matmul_plan(MTTrainingMatmul *plan, uint64_t capacity,
        uint64_t a, uint64_t b, uint64_t out, int64_t rank, int64_t k,
        const int64_t *dims, const int64_t *sa, const int64_t *sb) {
    if (!plan || !dims || !sa || !sb || rank < 2 || rank > MTMatMaxRank ||
        k <= 0 || k > UINT32_MAX || capacity > UINT32_MAX ||
        a >= capacity || b >= capacity || out >= capacity) return 0;
    MTTrainingMatmul d = {0};
    d.a = a; d.b = b; d.out = out; d.rank = rank; d.k = k;
    uint64_t count = 1, lastA = a, lastB = b;
    for (int64_t i = 0; i < rank; ++i) {
        if (dims[i] <= 0 || dims[i] > UINT32_MAX || sa[i] < 0 || sa[i] > UINT32_MAX ||
            sb[i] < 0 || sb[i] > UINT32_MAX) return 0;
        d.dims[i] = dims[i]; d.sa[i] = sa[i]; d.sb[i] = sb[i];
        if (i == rank-2) d.batches = count;
        count *= d.dims[i];
        lastA += (uint64_t)((i == rank-1 ? k : dims[i])-1) * d.sa[i];
        lastB += (uint64_t)((i == rank-2 ? k : dims[i])-1) * d.sb[i];
        if (count > capacity-out || lastA >= capacity || lastB >= capacity) return 0;
    }
    if ((out <= lastA && a < out+count) || (out <= lastB && b < out+count)) return 0;
    *plan = d;
    return 1;
}

static inline int mt_training_can_tile2(const MTTrainingMatmul *d) {
    return d->rank == 2 && d->k >= 64 && d->dims[0] >= 64 && d->dims[1] >= 64 &&
           !(d->dims[0] % 2) && !(d->dims[1] % 2);
}
#endif

static inline void mt_training_matmul_element(MT_DEVICE float *arena,
        MT_CONSTANT MTTrainingMatmul *d, MTMatIndex x, MTMatIndex y, MTMatIndex batch) {
    MTMatIndex r = d->rank-2, ac = d->sa[r+1], br = d->sb[r];
    MTMatIndex a = d->a + y*d->sa[r], b = d->b + x*d->sb[r+1];
    MTMatIndex index = batch;
    for (MTMatIndex i = r; i > 0; --i) {
        MTMatIndex coord = index % d->dims[i-1];
        index /= d->dims[i-1];
        a += coord*d->sa[i-1];
        b += coord*d->sb[i-1];
    }
    // Match mt_matmul13 on ARM64, including the pairwise NEON reduction
    // and its scalar tail. Strided products accumulate in ascending K order.
    MTMatIndex t = 0;
    float sum = 0.0f;
#if defined(__METAL_VERSION__) || (defined(__aarch64__) && defined(__ARM_NEON))
    if (ac == 1 && br == 1) {
        float s0 = 0.0f, s1 = 0.0f, s2 = 0.0f, s3 = 0.0f;
        for (; d->k-t >= 4; t += 4) {
            s0 += arena[a+t]   * arena[b+t];
            s1 += arena[a+t+1] * arena[b+t+1];
            s2 += arena[a+t+2] * arena[b+t+2];
            s3 += arena[a+t+3] * arena[b+t+3];
        }
        sum = (s0+s1)+(s2+s3);
    }
#endif
    for (; t < d->k; ++t) sum += arena[a+t*ac] * arena[b+t*br];
    arena[d->out + (batch*d->dims[r]+y)*d->dims[r+1]+x] = sum;
}

// One thread owns four outputs. Reuse each input twice while retaining
// the scalar kernel's reduction order independently for each result.
typedef struct { float tl, tr, bl, br; } MTMatQuad;

static inline MTMatQuad mt_training_outer(MTMatQuad s, MT_DEVICE const float *arena,
        MTMatIndex a, MTMatIndex b, MTMatIndex row, MTMatIndex col) {
    float top = arena[a], bottom = arena[a+row];
    float left = arena[b], right = arena[b+col];
    s.tl += top*left;
    s.tr += top*right;
    s.bl += bottom*left;
    s.br += bottom*right;
    return s;
}

static inline MTMatQuad mt_training_quad_add(MTMatQuad a, MTMatQuad b) {
    MTMatQuad sum = {a.tl+b.tl, a.tr+b.tr, a.bl+b.bl, a.br+b.br};
    return sum;
}

static inline void mt_training_matmul_tile2(MT_DEVICE float *arena,
        MT_CONSTANT MTTrainingMatmul *d, MTMatIndex x, MTMatIndex y) {
    MTMatIndex row = d->sa[0], col = d->sb[1];
    MTMatIndex a = d->a + 2*y*row, b = d->b + 2*x*col;
    MTMatIndex t = 0;
    MTMatQuad sum = {0,0,0,0};
#if defined(__METAL_VERSION__) || (defined(__aarch64__) && defined(__ARM_NEON))
    if (d->sa[1] == 1 && d->sb[0] == 1) {
        MTMatQuad s0 = sum, s1 = sum, s2 = sum, s3 = sum;
        for (; d->k-t >= 4; t += 4) {
            s0 = mt_training_outer(s0,arena,a+t,b+t,row,col);
            s1 = mt_training_outer(s1,arena,a+t+1,b+t+1,row,col);
            s2 = mt_training_outer(s2,arena,a+t+2,b+t+2,row,col);
            s3 = mt_training_outer(s3,arena,a+t+3,b+t+3,row,col);
        }
        sum = mt_training_quad_add(mt_training_quad_add(s0,s1),mt_training_quad_add(s2,s3));
    }
#endif
    for (; t < d->k; ++t)
        sum = mt_training_outer(sum,arena,a+t*d->sa[1],b+t*d->sb[0],row,col);
    MTMatIndex n = d->dims[1], out = d->out + 2*y*n + 2*x;
    arena[out] = sum.tl;
    arena[out+1] = sum.tr;
    arena[out+n] = sum.bl;
    arena[out+n+1] = sum.br;
}

#ifdef __METAL_VERSION__
kernel void training_matmul2(device float *arena [[buffer(0)]],
                             constant MTTrainingMatmul *d [[buffer(1)]],
                             uint2 p [[thread_position_in_grid]]) {
    mt_training_matmul_tile2(arena, d, p.x, p.y);
}

kernel void training_matmul(device float *arena [[buffer(0)]],
                            constant MTTrainingMatmul *d [[buffer(1)]],
                            uint3 p [[thread_position_in_grid]]) {
    mt_training_matmul_element(arena, d, p.x, p.y, p.z);
}
#endif
#undef MT_DEVICE
#undef MT_CONSTANT
#endif
