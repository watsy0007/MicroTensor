#include <metal_stdlib>
using namespace metal;
#pragma clang fp contract(off)

// Both backward kernels accumulate in ascending batch order.
kernel void mnist_dw(device const float *x [[buffer(0)]],
                     device const float *dy [[buffer(1)]],
                     device float *dw [[buffer(2)]],
                     uint2 p [[thread_position_in_grid]]) {
    float sum = 0.0f;
    for (uint t = 0; t < MT_BATCH; ++t)
        sum += x[t*784+p.x] * dy[t*MT_WIDTH+p.y];
    dw[p.x*MT_WIDTH+p.y] = sum;
}

// Grid x covers contiguous outputs, y covers groups of four rows.
kernel void mnist_dw4(device const float4 *x [[buffer(0)]],
                      device const float4 *dy [[buffer(1)]],
                      device float4 *dw [[buffer(2)]],
                      uint2 p [[thread_position_in_grid]]) {
    float4 a = 0.0f, b = 0.0f, c = 0.0f, d = 0.0f;
    for (uint t = 0; t < MT_BATCH; ++t) {
        float4 v = x[t*196+p.y], g = dy[t*(MT_WIDTH/4)+p.x];
        a += v.x*g; b += v.y*g; c += v.z*g; d += v.w*g;
    }
    uint i = p.y*MT_WIDTH+p.x;
    dw[i] = a; dw[i+MT_WIDTH/4] = b; dw[i+MT_WIDTH/2] = c; dw[i+3*MT_WIDTH/4] = d;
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
    y[p.y*MT_WIDTH+p.x] = reduce4(sum);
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
    uint dst = p.y*MT_WIDTH+p.x;
    y[dst] = float2(reduce4(a), reduce4(b));
    y[dst+MT_WIDTH/2] = float2(reduce4(c), reduce4(d));
}

// Four rows reuse each weight vector. Keep the four reduction lanes
// independent for each dot product, including the short final batch tile.
kernel void mnist_forward4(device const float4 *x [[buffer(0)]],
                           device const float4 *w [[buffer(1)]],
                           device float4 *y [[buffer(2)]],
                           uint2 p [[thread_position_in_grid]]) {
    const uint row = 4*p.y, col = 4*p.x;
    float4 sums[4][4] = {};
    for (uint t = 0; t < 196; ++t) {
        float4 weights[4];
        #pragma unroll
        for (uint j = 0; j < 4; ++j)
            weights[j] = w[(col+j)*196+t];
        #pragma unroll
        for (uint i = 0; i < 4; ++i) {
            if (row+i < MT_BATCH) {
                float4 v = x[(row+i)*196+t];
                #pragma unroll
                for (uint j = 0; j < 4; ++j)
                    sums[i][j] += v * weights[j];
            }
        }
    }
    #pragma unroll
    for (uint i = 0; i < 4; ++i) {
        if (row+i < MT_BATCH)
            y[(row+i)*(MT_WIDTH/4)+p.x] = float4(reduce4(sums[i][0]), reduce4(sums[i][1]),
                                                reduce4(sums[i][2]), reduce4(sums[i][3]));
    }
}

// SiLU reuses the first projection in place. The CPU backward pass consumes
// both the exponential and the denominator from this exact evaluation.
kernel void mnist_silu(device float *h [[buffer(0)]],
                       device const float *bias [[buffer(1)]],
                       device float *e [[buffer(2)]],
                       device float *d [[buffer(3)]],
                       uint i [[thread_position_in_grid]]) {
    float z = h[i] + bias[i%MT_WIDTH];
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
inline float2 calibrated_silu(float z, device const uint *table) {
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
    return float2(ex, q);
}

kernel void mnist_silu_calibrated(device float *h [[buffer(0)]],
                                  device const float *bias [[buffer(1)]],
                                  device float *e [[buffer(2)]],
                                  device float *d [[buffer(3)]],
                                  device const uint *table [[buffer(4)]],
                                  uint i [[thread_position_in_grid]]) {
    float z = h[i] + bias[i%MT_WIDTH];
    float2 pair = calibrated_silu(z, table);
    float ex = pair.x, q = pair.y;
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
    for (uint k = 0; k < MT_WIDTH/4; ++k)
        sum += h[row*(MT_WIDTH/4)+k] * w[col*(MT_WIDTH/4)+k];
    float value = reduce4(sum);
    projection[i] = value;
    logits[i] = value + bias[col];
}

// A max-shifted ten-way softmax has a normalizer in [1,10]. The packed
// table contains a four-bit correction for each FP32 input in that interval.
inline float loss_log(float x, device const uchar *table) {
    if (!(x >= 1.0f && x <= 10.0f)) return log(x);
    uint index = as_type<uint>(x) - 0x3f800000u;
    uint delta = (uint(table[index/2]) >> (4*(index%2))) & 15u;
    return as_type<float>(as_type<uint>(log(x)) + delta - 8u);
}

kernel void mnist_log_scan(device float *out [[buffer(0)]],
                           device const uchar *table [[buffer(1)]],
                           constant uint &base [[buffer(2)]],
                           uint i [[thread_position_in_grid]]) {
    out[i] = loss_log(as_type<float>(base+i), table);
}

// Refine the quotient and check rounding against the adjacent FP32 value.
// The loss and optimizer use positive denominators.
inline float training_div(float a, float b) {
    float q = a / b;
    if (q == 0.0f || !isfinite(q)) return q;
    q += fma(-q, b, a) / b;
    float rem = fma(-q, b, a);
    if (rem == 0.0f) return q;
    uint bits = as_type<uint>(q);
    float other = as_type<float>((rem > 0.0f) == (q > 0.0f) ? bits+1u : bits-1u);
    float halfStep = (0.5f * fabs(other-q)) * b;
    return fabs(rem) > halfStep || (fabs(rem) == halfStep && (bits & 1u)) ? other : q;
}

// One thread owns a whole row. Preserve the forward and adjoint reduction
// orders, including the individual target multiplications for dense labels.
kernel void mnist_cross_entropy(device float *y [[buffer(0)]],
                                device const float *target [[buffer(1)]],
                                device float *rows [[buffer(2)]],
                                device const uint *expTable [[buffer(3)]],
                                device const uchar *logTable [[buffer(4)]],
                                uint r [[thread_position_in_grid]]) {
    uint base = 10*r;
    float mx = -INFINITY, sum = 0.0f, mass = 0.0f, value = 0.0f;
    float ex[10], direct[10];
    for (uint j = 0; j < 10; ++j)
        if (mx <= y[base+j]) mx = y[base+j];
    for (uint j = 0; j < 10; ++j) {
        ex[j] = calibrated_silu(mx-y[base+j], expTable).x;
        sum += ex[j];
    }
    float logSum = loss_log(sum, logTable);
    for (uint j = 0; j < 10; ++j) {
        float t = target[base+j];
        value += t * ((y[base+j]-mx) - logSum);
        direct[j] = (-1.0f / float(MT_BATCH)) * t;
        mass += -direct[j];
    }
    rows[r] = value;
    float scale = training_div(mass, sum);
    for (uint j = 0; j < 10; ++j) y[base+j] = direct[j] + scale * ex[j];
}

kernel void mnist_output_grad(device const float *h [[buffer(0)]],
                              device const float *dy [[buffer(1)]],
                              device const float *rows [[buffer(2)]],
                              device float *dw [[buffer(3)]],
                              device float *db [[buffer(4)]],
                              device float *loss [[buffer(5)]],
                              uint i [[thread_position_in_grid]]) {
    float sum = 0.0f;
    for (uint r = 0; r < MT_BATCH; ++r) sum += h[r*MT_WIDTH+i/10] * dy[r*10+i%10];
    dw[i] = sum;
    if (i < 10) {
        float bias = 0.0f;
        for (uint r = 0; r < MT_BATCH; ++r) bias += dy[r*10+i];
        db[i] = bias;
    }
    if (i == 0) {
        float total = 0.0f;
        for (uint r = 0; r < MT_BATCH; ++r) total += rows[r];
        loss[0] = -training_div(total, float(MT_BATCH));
    }
}

kernel void mnist_hidden_grad(device float *h [[buffer(0)]],
                              device const float *dy [[buffer(1)]],
                              device const float *w [[buffer(2)]],
                              device const float *e [[buffer(3)]],
                              device const float *den [[buffer(4)]],
                              uint i [[thread_position_in_grid]]) {
    float u = 0.0f;
    for (uint j = 0; j < 10; ++j) u += dy[i/MT_WIDTH*10+j] * w[j*MT_WIDTH+i%MT_WIDTH];
    float prod = u*h[i];
    h[i] = training_div(u,den[i]) + (-((-training_div(prod,den[i])) * e[i]));
}

kernel void mnist_hidden_bias(device const float *dh [[buffer(0)]],
                              device float *db [[buffer(1)]],
                              uint i [[thread_position_in_grid]]) {
    float sum = 0.0f;
    for (uint r = 0; r < MT_BATCH; ++r) sum += dh[r*MT_WIDTH+i];
    db[i] = sum;
}

// Compare x with (q +/- step/2)^2. At equality with q*step the
// remaining quarter-step squared puts the exact root on the lower side.
inline float training_sqrt(float x) {
    float q = sqrt(x);
    if (q == 0.0f || !isfinite(q)) return q;
    float r = fma(-q, q, x);
    if (r == 0.0f) return q;
    uint bits = as_type<uint>(q);
    float other = as_type<float>(r > 0.0f ? bits+1u : bits-1u);
    float threshold = q * fabs(other-q);
    return (r > threshold || r <= -threshold) ? other : q;
}

// Metal may flush subnormal FP32 arithmetic to zero. For very small first
// moments, work at 2^64 scale, where one subnormal unit is 2^-85. Decode
// and encode the subnormal range using bits, without arithmetic on it.
inline float adam_lift(uint bits) {
    uint mag = bits & 0x7fffffffu;
    if (mag >= 0x00800000u) return as_type<float>(bits + (64u << 23));
    float x = float(mag) * 0x1p-85f;
    return bits >> 31 ? -x : x;
}

inline uint adam_pack(float x) {
    if (!isfinite(x) || fabs(x) >= 0x1p-62f) return as_type<uint>(x * 0x1p-64f);
    return (as_type<uint>(x) & 0x80000000u) | uint(fabs(x) * 0x1p85f);
}

// Round after each CPU operation. When the scaled FP32 result lands
// exactly halfway between units, the FMA residual breaks a false tie.
inline float adam_round(float x, float residual) {
    if (fabs(x) >= 0x1p-62f) return x;
    float units = x * 0x1p85f;
    float n = rint(units);
    if (fabs(units-n) == 0.5f && residual != 0.0f)
        n = residual > 0.0f ? ceil(units) : floor(units);
    return copysign(fabs(n) * 0x1p-85f, x);
}

inline float adam_product(float a, float b) {
    float p = a*b;
    return adam_round(p, fma(a,b,-p));
}

inline float adam_quotient(float a, float b) {
    float q = training_div(a,b);
    return adam_round(q, fma(-q,b,a));
}

// Two banks of [w0..3, c1, c2, m0..3, v0..3], loss and dW/db pairs.
// No thread reads the new bank. Compute shared corrections locally and
// have just one thread persist them, avoiding a grid-wide barrier.
struct AdamArgs {
    uint offset[33];
    float lr, b1, b2, eps, wd;
};

kernel void mnist_adam(device float *arena [[buffer(0)]],
                        constant AdamArgs &a [[buffer(1)]],
                        device atomic_uint *invalid [[buffer(2)]],
                        uint i [[thread_position_in_grid]]) {
    const uint b1 = 784u*MT_WIDTH, w2 = b1+MT_WIDTH, b2 = w2+10u*MT_WIDTH;
    uint k = i < b1 ? 0u : i < w2 ? 1u : i < b2 ? 2u : 3u;
    uint j = i - (k == 0 ? 0u : k == 1 ? b1 : k == 2 ? w2 : b2);
    uint g = k == 0 ? (j % 784u)*MT_WIDTH + j/784u :
             k == 2 ? (j % MT_WIDTH)*10u + j/MT_WIDTH : j;
    float x = arena[a.offset[29+k]+g];
    float u1 = 1.0f-a.b1, u2 = 1.0f-a.b2;
    float ca = a.b1 * arena[a.offset[4]] + u1;
    float cb = a.b2 * arena[a.offset[5]] + u2;
    float old = arena[a.offset[6+k]+j];
    float v = a.b2 * arena[a.offset[10+k]+j] + u2*(x*x);
    float denom = training_sqrt(training_div(v,cb)) + a.eps;
    uint mb = as_type<uint>(old), xb = as_type<uint>(x);
    uint magnitude = (mb | xb) & 0x7fffffffu;
    float m, direction;
    if (magnitude != 0u && (mb & 0x7fffffffu) < as_type<uint>(0x1p-80f)
                        && (xb & 0x7fffffffu) < as_type<uint>(0x1p-80f)) {
        float lifted = adam_product(a.b1,adam_lift(mb)) + adam_product(u1,adam_lift(xb));
        m = as_type<float>(adam_pack(lifted));
        float corrected = adam_quotient(lifted,ca);
        direction = as_type<float>(adam_pack(adam_quotient(corrected,denom)));
    } else {
        m = a.b1 * old + u1*x;
        direction = training_div(training_div(m,ca),denom);
    }
    float w = arena[a.offset[k]+j];
    if (a.wd != 0.0f) w *= 1.0f - a.lr*a.wd;
    w -= a.lr*direction;
    arena[a.offset[14+k]+j] = w;
    arena[a.offset[20+k]+j] = m;
    arena[a.offset[24+k]+j] = v;
    bool bad = !isfinite(w) || !isfinite(m) || !isfinite(v);
    if (i == 0) {
        arena[a.offset[18]] = ca;
        arena[a.offset[19]] = cb;
        bad = bad || !isfinite(ca) || !isfinite(cb) || !isfinite(arena[a.offset[28]]);
    }
    if (bad) atomic_store_explicit(invalid, 1u, memory_order_relaxed);
}
