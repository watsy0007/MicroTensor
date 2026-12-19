#import <Metal/Metal.h>
#include <stdio.h>
#include "metal_smoke.h"
int mt_metal_smoke(void) {
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) return 1;
        NSError *error = nil;
        NSString *source = @"#include <metal_stdlib>\nusing namespace metal;\n"
            @"kernel void twice(device float *x [[buffer(0)]], uint i [[thread_position_in_grid]]) { x[i] *= 2.0f; }";
        id<MTLLibrary> lib = [device newLibraryWithSource:source options:nil error:&error];
        if (!lib) { NSLog(@"%@", error); return 2; }
        id<MTLFunction> fn = [lib newFunctionWithName:@"twice"];
        if (!fn) return 3;
        id<MTLComputePipelineState> pipe = [device newComputePipelineStateWithFunction:fn error:&error];
        if (!pipe) { NSLog(@"%@", error); return 4; }
        float input[] = {1, 2, 3, 4};
        id<MTLBuffer> buffer = [device newBufferWithBytes:input length:sizeof input options:MTLResourceStorageModeShared];
        id<MTLCommandQueue> queue = [device newCommandQueue];
        if (!buffer || !queue) return 5;
        id<MTLCommandBuffer> cmd = [queue commandBuffer];
        id<MTLComputeCommandEncoder> enc = [cmd computeCommandEncoder];
        if (!cmd || !enc) return 6;
        [enc setComputePipelineState:pipe];
        [enc setBuffer:buffer offset:0 atIndex:0];
        [enc dispatchThreads:MTLSizeMake(4,1,1) threadsPerThreadgroup:MTLSizeMake(4,1,1)];
        [enc endEncoding];
        [cmd commit];
        [cmd waitUntilCompleted];
        if (cmd.status != MTLCommandBufferStatusCompleted) { NSLog(@"%@", cmd.error); return 7; }
        const float *out = buffer.contents;
        for (int i=0;i<4;i++) if (out[i] != 2*input[i]) return 8;
        printf("device=%s unified=%d result=[2,4,6,8]\n", device.name.UTF8String, (int)device.hasUnifiedMemory);
        return 0;
    }
}
