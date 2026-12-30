#ifndef MT_TRAINING_OPS_H
#define MT_TRAINING_OPS_H

// Shared by the Metal shader and CPU schedule replay.
#ifdef __METAL_VERSION__
typedef uint MTOpIndex;
#define MT_DEVICE device
#define MT_CONSTANT constant
#else
#include <stdint.h>
typedef uint32_t MTOpIndex;
#define MT_DEVICE
#define MT_CONSTANT const
#endif

enum { MTTrainCopy = 1, MTTrainSum = 2, MTTrainSumProducts = 3,
       MTTrainAddProduct = 4, MTTrainAdd = 5, MTTrainSub = 6, MTTrainMul = 7 };
typedef struct {
    MTOpIndex op, rank, count, width, step, out, a, b;
    MTOpIndex spanA, spanB;
    MTOpIndex dims[8], sa[8], sb[8];
} MTTrainingOp;

#ifndef __METAL_VERSION__
// A fused expression uses two adjacent records with the same output
// and iteration shape. The second record supplies the right product.
static inline int mt_training_fused(int64_t op) {
    return op == MTTrainSumProducts || op == MTTrainAddProduct;
}

static inline int mt_training_right_product(const int64_t *code) {
    const int64_t *right = code + 6 + 3*code[4];
    if (right[0] != MTTrainMul || right[1] != code[1] || right[4] != code[4]) return 0;
    for (int i = 0; i < code[4]; ++i)
        if (code[6+i] != right[6+i]) return 0;
    return 1;
}

// For a reduction the descriptor carries the input shape and axis.
// All offsets and strides are in FP32 elements. The CPU replay supplies
// three independent pointers, whereas Metal uses a single shared arena.
static inline int mt_training_op_shape(MTTrainingOp *plan, const int64_t *code) {
    int64_t op = code[0], rank = code[4], axis = code[5];
    if (rank < 0 || rank > 8 ||
        op < MTTrainCopy || op > MTTrainMul ||
        (op == MTTrainSum && (axis < 0 || axis >= rank))) return 0;
    const int64_t *dims = code+6, *sa = dims+rank, *sb = sa+rank;
    MTTrainingOp d = {0};
    d.op = op; d.rank = rank;
    uint64_t count = 1, spanA = 1, spanB = 1;
    for (int i = 0; i < rank; ++i) {
        if (dims[i] < 1 || dims[i] > UINT32_MAX || sa[i] < 0 || sa[i] > UINT32_MAX ||
            sb[i] < 0 || sb[i] > UINT32_MAX) return 0;
        d.dims[i] = dims[i]; d.sa[i] = sa[i]; d.sb[i] = sb[i];
        spanA += (uint64_t)(dims[i]-1)*d.sa[i];
        spanB += (uint64_t)(dims[i]-1)*d.sb[i];
        if (op == MTTrainSum && i == axis) {
            d.width = d.dims[i]; d.step = d.sa[i]; d.dims[i] = 1;
        }
        count *= d.dims[i];
        if (spanA > UINT32_MAX || spanB > UINT32_MAX || count > UINT32_MAX) return 0;
    }
    d.count = count; d.spanA = spanA; d.spanB = spanB;
    *plan = d;
    return 1;
}

static inline int mt_training_op_plan(MTTrainingOp *d, const int64_t *code,
        uint64_t capacity, uint64_t out, uint64_t a, uint64_t b) {
    if (!mt_training_op_shape(d,code) || capacity > UINT32_MAX ||
        out >= capacity || a >= capacity || b >= capacity ||
        out+d->count > capacity || a+d->spanA > capacity || b+d->spanB > capacity ||
        (out < a+d->spanA && a < out+d->count) ||
        (out < b+d->spanB && b < out+d->count)) return 0;
    d->out = out; d->a = a; d->b = b;
    return 1;
}
#endif

static inline float mt_training_op_value(MT_DEVICE const float *a,
        MT_DEVICE const float *b, MT_CONSTANT MTTrainingOp *d, MTOpIndex i) {
    MTOpIndex pos = i, x = 0, y = 0;
    for (MTOpIndex j = d->rank; j > 0; --j) {
        MTOpIndex coord = pos % d->dims[j-1];
        pos /= d->dims[j-1];
        x += coord*d->sa[j-1];
        y += coord*d->sb[j-1];
    }
    if (d->op == MTTrainSum) {
        // Preserve the scalar accumulation order of mt_reduce.
        float sum = 0.0f;
        for (MTOpIndex t = 0; t < d->width; ++t) sum += a[x+t*d->step];
        return sum;
    }
    if (d->op == MTTrainCopy || d->op == MTTrainAddProduct) return a[x];
    if (d->op == MTTrainAdd) return a[x]+b[y];
    if (d->op == MTTrainSub) return a[x]-b[y];
    return a[x]*b[y];
}

#ifdef __METAL_VERSION__
kernel void training_op(device float *arena [[buffer(0)]],
                        constant MTTrainingOp *d [[buffer(1)]],
                        uint i [[thread_position_in_grid]]) {
    float value = mt_training_op_value(arena+d->a,arena+d->b,d,i);
    if (d->op == MTTrainSumProducts || d->op == MTTrainAddProduct)
        value += mt_training_op_value(arena+d[1].a,arena+d[1].b,d+1,i);
    arena[d->out+i] = value;
}
#endif
#undef MT_DEVICE
#undef MT_CONSTANT
#endif
