// Replay the Expr kernel table on macOS. Inputs are synthetic, not model data.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "generated_elementwise.h"
#include <stdio.h>
#include <math.h>

typedef struct {
    unsigned kernel, row, n, output, count, sizes[29];
} Launch;

static const Launch launches[] = {
#include "expr-launches.h"
};

static int replay(id<MTLDevice> device, id<MTLCommandQueue> queue,
                  id<MTLComputePipelineState> pipeline, Launch l, unsigned trial,
                  double *peak) {
    if (!pipeline || !l.n || !l.output || !l.count || l.count > 29) return 1;
    id<MTLCommandBuffer> command = [queue commandBuffer];
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) return 1;
    [encoder setComputePipelineState:pipeline];
    const size_t bytes = sizeof(float) * (l.output + 1);
    id<MTLBuffer> output = [device newBufferWithLength:bytes options:MTLResourceStorageModeShared];
    if (!output) return 1;
    float *actual = output.contents;
    for (unsigned i = 0; i < l.output; ++i) actual[i] = NAN;
    actual[l.output] = -12345;
    [encoder setBuffer:output offset:0 atIndex:0];

    float *inputs[29];
    for (unsigned j = 0; j < l.count; ++j) {
        id<MTLBuffer> input = [device newBufferWithLength:l.sizes[j]*sizeof(float)
                                                 options:MTLResourceStorageModeShared];
        if (!input) return 1;
        inputs[j] = input.contents;
        // Positive, bounded values keep sqrt and division well-defined.
        for (unsigned i = 0; i < l.sizes[j]; ++i)
            inputs[j][i] = 0.25f + ((13*i + 7*j + 19*trial) % 41) / 32.0f;
        [encoder setBuffer:input offset:0 atIndex:j+1];
    }
    [encoder setBytes:&l.n length:sizeof(l.n) atIndex:l.count+1];
    NSUInteger width = pipeline.threadExecutionWidth;
    if (!width || width > pipeline.maxTotalThreadsPerThreadgroup) return 1;
    // Row kernels use one SIMD group per row. Pointwise kernels guard the tail.
    NSUInteger groups = l.row ? l.n : (l.n + width - 1) / width;
    [encoder dispatchThreadgroups:MTLSizeMake(groups,1,1)
            threadsPerThreadgroup:MTLSizeMake(width,1,1)];
    [encoder endEncoding];

    __attribute__((objc_precise_lifetime)) NSMutableData *reference = [NSMutableData dataWithLength:bytes];
    float *expected = reference.mutableBytes;
    for (unsigned i = 0; i < l.output; ++i) expected[i] = NAN;
    expected[l.output] = -12345;
    mt_m61_run(l.kernel, expected, inputs, l.n);
    [command commit];
    [command waitUntilCompleted];
    if (command.status != MTLCommandBufferStatusCompleted) {
        NSLog(@"GPU command failed: %@", command.error);
        return 1;
    }
    if (actual[l.output] != -12345 || expected[l.output] != -12345) {
        fprintf(stderr, "output guard overwritten\n");
        return 1;
    }
    for (unsigned i = 0; i < l.output; ++i) {
        double delta = fabs((double)actual[i] - expected[i]);
        if (!isfinite(delta) || delta > 2e-5 + 2e-5 * fabs(expected[i])) {
            fprintf(stderr, "element=%u CPU=%g GPU=%g\n", i, expected[i], actual[i]);
            return 1;
        }
        *peak = fmax(*peak, delta);
    }
    return 0;
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc != 2) return 1;
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        id<MTLCommandQueue> queue = [device newCommandQueue];
        if (!queue) { fprintf(stderr, "Metal device unavailable\n"); return 1; }
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        NSError *error = nil;
        id<MTLLibrary> lib = [device newLibraryWithURL:url error:&error];
        if (!lib) { NSLog(@"metallib: %@", error); return 1; }
        NSMutableArray *pipelines = [NSMutableArray array];
        double peak = 0;
        const size_t count = sizeof(launches) / sizeof(launches[0]);
        for (size_t i = 0; i < count; ++i) {
            Launch l = launches[i];
            if (l.kernel == pipelines.count) {
                NSString *name = [NSString stringWithFormat:@"k%u", l.kernel];
                id<MTLFunction> f = [lib newFunctionWithName:name];
                if (!f) { NSLog(@"missing %@", name); return 1; }
                id<MTLComputePipelineState> p = [device newComputePipelineStateWithFunction:f error:&error];
                if (!p) { NSLog(@"%@ pipeline: %@", name, error); return 1; }
                [pipelines addObject:p];
            }
            if (l.kernel >= pipelines.count) return 1;
            for (unsigned trial = 0; trial < 2; ++trial) {
                if (replay(device, queue, pipelines[l.kernel], l, trial, &peak)) {
                    fprintf(stderr, "FAIL launch=%zu kernel=k%u trial=%u\n", i, l.kernel, trial);
                    return 1;
                }
            }
        }
        if (!count || pipelines.count != lib.functionNames.count) return 1;
        printf("AOT Metal PASS kernels=%zu launches=%zu checks=%zu max_abs=%.9g\n",
               (size_t)pipelines.count, count, 2*count, peak);
        return 0;
    }
}
