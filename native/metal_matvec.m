#include "metal_runtime.m"
#include "metal_matvec.h"
/* Separate benchmark extension: pipeline setup is cached per context via associated objects. */
#import <objc/runtime.h>
static char cache_key;
static NSString *const source = @"#include <metal_stdlib>\nusing namespace metal;\n"
"kernel void mv0(device const float* w [[buffer(0)]], device const float* x [[buffer(1)]], device float* y [[buffer(2)]], constant uint& n [[buffer(3)]], uint r [[thread_position_in_grid]]) { float s=0; for(uint j=0;j<n;++j) s=fma(w[ulong(r)*n+j],x[j],s); y[r]=s; }\n"
"kernel void mv1(device const float* w [[buffer(0)]], device const float* x [[buffer(1)]], device float* y [[buffer(2)]], constant uint& n [[buffer(3)]], uint r [[threadgroup_position_in_grid]], uint lane [[thread_index_in_simdgroup]], uint width [[threads_per_simdgroup]]) { float s=0; for(uint j=lane;j<n;j+=width) s=fma(w[ulong(r)*n+j],x[j],s); s=simd_sum(s); if(lane==0) y[r]=s; }\n";
int mt_metal_matvec(MTMetal *c, MTMetalBuffer *w, MTMetalBuffer *x, MTMetalBuffer *y, unsigned m, unsigned n, unsigned v, unsigned repeats) {
    if (!c || !w || !x || !y || !m || !n || v>1 || !repeats || w==x || w==y || x==y || w->bytes/sizeof(float)/n<m || x->bytes/sizeof(float)<n || y->bytes/sizeof(float)<m) return -1;
    @autoreleasepool {
        id<MTLCommandQueue> q=(__bridge id)c->queue;
        id<MTLDevice> d=q.device;
        id<MTLBuffer> wb=(__bridge id)w->object, xb=(__bridge id)x->object, yb=(__bridge id)y->object;
        if(wb.device!=d || xb.device!=d || yb.device!=d) return -1;
        NSArray *ps=objc_getAssociatedObject(q,&cache_key);
        if(!ps) {
            NSError *err=nil;
            id<MTLLibrary> lib=[d newLibraryWithSource:source options:nil error:&err];
            if(!lib) { NSLog(@"%@",err); return -1; }
            NSMutableArray *a=[NSMutableArray array];
            for(NSString *name in @[@"mv0",@"mv1"]) {
                id<MTLFunction> f=[lib newFunctionWithName:name];
                if(!f) return -1;
                id<MTLComputePipelineState> p=[d newComputePipelineStateWithFunction:f error:&err];
                if(!p) { NSLog(@"%@",err); return -1; }
                [a addObject:p];
            }
            ps=a; objc_setAssociatedObject(q,&cache_key,ps,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        id<MTLComputePipelineState> p=ps[v];
        id<MTLCommandBuffer> cmd=[q commandBuffer]; if(!cmd) return -1;
        MTLSize group=MTLSizeMake(p.threadExecutionWidth,1,1);
        for(unsigned i=0;i<repeats;++i) {
            id<MTLComputeCommandEncoder> e=[cmd computeCommandEncoder]; if(!e) return -1;
            [e setComputePipelineState:p]; [e setBuffer:wb offset:0 atIndex:0]; [e setBuffer:xb offset:0 atIndex:1]; [e setBuffer:yb offset:0 atIndex:2]; [e setBytes:&n length:sizeof n atIndex:3];
            if(v==0) [e dispatchThreads:MTLSizeMake(m,1,1) threadsPerThreadgroup:group];
            else [e dispatchThreadgroups:MTLSizeMake(m,1,1) threadsPerThreadgroup:group];
            [e endEncoding];
        }
        [cmd commit]; [cmd waitUntilCompleted];
        if(cmd.status!=MTLCommandBufferStatusCompleted) { NSLog(@"%@",cmd.error); return -1; }
        return 0;
    }
}
