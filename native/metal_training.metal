#include <metal_stdlib>
using namespace metal;
#pragma clang fp contract(off)

// Both backward kernels accumulate in ascending batch order.
kernel void mnist_dw(device const float *x [[buffer(0)]],
                     device const float *dy [[buffer(1)]],
                     device float *dw [[buffer(2)]],
                     uint2 p [[thread_position_in_grid]]) {
    float sum = 0.0f;
    for (uint t = 0; t < 100; ++t)
        sum += x[t*784+p.x] * dy[t*128+p.y];
    dw[p.x*128+p.y] = sum;
}

// Grid x covers contiguous outputs, y covers groups of four rows.
kernel void mnist_dw4(device const float4 *x [[buffer(0)]],
                      device const float4 *dy [[buffer(1)]],
                      device float4 *dw [[buffer(2)]],
                      uint2 p [[thread_position_in_grid]]) {
    float4 a = 0.0f, b = 0.0f, c = 0.0f, d = 0.0f;
    for (uint t = 0; t < 100; ++t) {
        float4 v = x[t*196+p.y], g = dy[t*32+p.x];
        a += v.x*g; b += v.y*g; c += v.z*g; d += v.w*g;
    }
    uint i = p.y*4*32+p.x;
    dw[i] = a; dw[i+32] = b; dw[i+64] = c; dw[i+96] = d;
}

// Mirror NEON's four independent lanes and pairwise vaddvq_f32.
inline float reduce4(float4 v) { return (v.x+v.y)+(v.z+v.w); }

kernel void mnist_forward(device const float4 *x [[buffer(0)]],
                          device const float4 *w [[buffer(1)]],
                          device float *y [[buffer(2)]],
                          uint2 p [[thread_position_in_grid]]) {
    float4 sum = 0.0f;
    for (uint t = 0; t < 196; ++t)
        sum += x[p.y*196+t] * w[p.x*196+t];
    y[p.y*128+p.x] = reduce4(sum);
}

kernel void mnist_forward2(device const float4 *x [[buffer(0)]],
                           device const float4 *w [[buffer(1)]],
                           device float2 *y [[buffer(2)]],
                           uint2 p [[thread_position_in_grid]]) {
    float4 a = 0.0f, b = 0.0f, c = 0.0f, d = 0.0f;
    for (uint t = 0; t < 196; ++t) {
        uint i = p.y*392+t, j = p.x*392+t;
        float4 x0 = x[i], x1 = x[i+196], w0 = w[j], w1 = w[j+196];
        a += x0*w0; b += x0*w1; c += x1*w0; d += x1*w1;
    }
    uint dst = p.y*128+p.x;
    y[dst] = float2(reduce4(a), reduce4(b));
    y[dst+64] = float2(reduce4(c), reduce4(d));
}

// SiLU reuses the first projection in place. The CPU backward pass consumes
// both the exponential and the denominator from this exact evaluation.
kernel void mnist_silu(device float *h [[buffer(0)]],
                       device const float *bias [[buffer(1)]],
                       device float *e [[buffer(2)]],
                       device float *d [[buffer(3)]],
                       uint i [[thread_position_in_grid]]) {
    float z = h[i] + bias[i%128];
    float ex = exp(-z);
    float den = 1.0f + ex;
    e[i] = ex;
    d[i] = den;
    h[i] = z / den;
}

// Compensated Horner step for exp(r), |r| <= ln(2)/2. The next coefficient
// dominates the product, so FastTwoSum recovers the addition residual.
struct Split { float hi, lo; };
inline Split horner(Split a, float r, float c, float tail) {
    float p = a.hi * r;
    float s = c + p;
    float residual = ((c - s) + p) + fma(a.hi, r, -p);
    return Split{s, fma(a.lo, r, residual + tail)};
}

inline float silu_exp(float x) {
    float k = rint(x * 1.44269504f);
    // The first two pieces of ln(2) have exact products with integer k.
    float a = x - k * 0.693115234375f;
    float b = k * 0.000031946226954460144f;
    float r = a - b;
    float delta = r - a;
    float dr = fma(k, 4.20091496e-11f, (a - (r - delta)) - (b + delta));

    // Coefficients are successive 1/n! split into FP32 and residual.
    Split v = {1.60590444e-10f, 0.0f};
    v = horner(v, r, 2.08767559e-09f, 1.10828391e-16f);
    v = horner(v, r, 2.50521079e-08f, 4.41762304e-16f);
    v = horner(v, r, 2.755732e-07f, -7.57511221e-15f);
    v = horner(v, r, 2.75573188e-06f, 3.79357122e-14f);
    v = horner(v, r, 2.48015876e-05f, -3.40699609e-13f);
    v = horner(v, r, 0.000198412701f, -2.72559687e-12f);
    v = horner(v, r, 0.00138888892f, -3.36310944e-11f);
    v = horner(v, r, 0.00833333377f, -4.34617203e-10f);
    v = horner(v, r, 0.0416666679f, -1.24176347e-09f);
    v = horner(v, r, 0.166666672f, -4.96705388e-09f);
    v = horner(v, r, 0.5f, 0.0f);
    v = horner(v, r, 1.0f, 0.0f);
    v = horner(v, r, 1.0f, 0.0f);
    return ldexp(v.hi + fma(dr, v.hi, v.lo), int(k));
}

// The optional table is sorted by the unsigned representation of z. Each
// exception records the host expf and quotient for that FP32 argument.
kernel void mnist_silu_calibrated(device float *h [[buffer(0)]],
                                  device const float *bias [[buffer(1)]],
                                  device float *e [[buffer(2)]],
                                  device float *d [[buffer(3)]],
                                  device const uint *table [[buffer(4)]],
                                  uint i [[thread_position_in_grid]]) {
    float z = h[i] + bias[i%128];
    uint key = as_type<uint>(z);
    uint mag = key & 0x7fffffffu;
    float ex = mag < 0x32800000u ? 1.0f :
               mag < 0x42a00000u ? silu_exp(-z) : exp(-z);
    float den = 1.0f + ex;
    float q = z / den;
    if (mag < 0x42a00000u)
        q += fma(-q, den, z) / den;

    if (table[0] == 0x53494c31u) {
        // training_silu_index.h packs a 10-bit suffix and two biased deltas.
        if (mag >= 0x32800000u && mag < 0x42a00000u) {
            uint side = (0x42a00000u - 0x32800000u) >> 10;
            uint bucket = ((mag - 0x32800000u) >> 10) + (key >> 31) * side;
            uint lo = table[1+bucket], hi = table[2+bucket];
            uint suffix = key & 1023u;
            while (lo < hi) {
                uint mid = (lo + hi) / 2;
                uint word = table[mid];
                if ((word >> 22) < suffix) lo = mid + 1;
                else if ((word >> 22) > suffix) hi = mid;
                else {
                    ex = as_type<float>(as_type<uint>(ex) + ((word >> 11) & 2047u) - 1024u);
                    q = as_type<float>(as_type<uint>(q) + (word & 2047u) - 1024u);
                    break;
                }
            }
        }
    } else {
        uint lo = 0, hi = table[0];
        while (lo < hi) {
            uint mid = (lo + hi) / 2;
            uint k = table[1+3*mid];
            if (k < key) lo = mid + 1;
            else if (k > key) hi = mid;
            else {
                ex = as_type<float>(table[2+3*mid]);
                q = as_type<float>(table[3+3*mid]);
                break;
            }
        }
    }
    e[i] = ex;
    d[i] = 1.0f + ex;
    h[i] = q;
}

kernel void mnist_logits(device const float4 *h [[buffer(0)]],
                         device const float4 *w [[buffer(1)]],
                         device const float *bias [[buffer(2)]],
                         device float *projection [[buffer(3)]],
                         device float *logits [[buffer(4)]],
                         uint i [[thread_position_in_grid]]) {
    uint row = i/10, col = i%10;
    float4 sum = 0.0f;
    for (uint k = 0; k < 32; ++k)
        sum += h[row*32+k] * w[col*32+k];
    float value = reduce4(sum);
    projection[i] = value;
    logits[i] = value + bias[col];
}
