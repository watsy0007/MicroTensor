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
