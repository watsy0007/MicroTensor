#include <metal_stdlib>
using namespace metal;
#if Q8
struct Weight { half d; char q[32]; };
#else
typedef float Weight;
#endif

// One SIMD group per (output channel, token tile). TILE=1 isolates batching.
kernel void project(device const Weight *w [[buffer(0)]],
                    device const float *x [[buffer(1)]],
                    device float *y [[buffer(2)]],
                    constant uint4 &shape [[buffer(3)]],
                    uint2 g [[threadgroup_position_in_grid]],
                    uint lane [[thread_index_in_simdgroup]],
                    uint width [[threads_per_simdgroup]]) {
    uint m=shape.x,k=shape.y,n=shape.z,first=g.y*TILE;
    float sums[TILE]={0};
    for(uint j=lane;j<k;j+=width) {
#if Q8
        device const Weight &block=w[ulong(g.x)*(k/32)+j/32];
        float a=float(block.d)*float(block.q[j%32]);
#else
        float a=w[ulong(g.x)*k+j];
#endif
        for(uint t=0;t<TILE;t++)
            if(first+t<m) sums[t]=fma(a,x[ulong(first+t)*k+j],sums[t]);
    }
    for(uint t=0;t<TILE;t++) {
        float v=simd_sum(sums[t]);
        if(lane==0 && first+t<m) y[ulong(first+t)*n+g.x]=v;
    }
}
