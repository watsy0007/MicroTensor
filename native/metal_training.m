#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "clock.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Both backward kernels accumulate in ascending batch order. The tiled grid uses
// x for the contiguous output dimension and y for groups of four rows.
static NSString *const source =
    @"#include <metal_stdlib>\n"
     "using namespace metal;\n"
     "#pragma clang fp contract(off)\n"
     "kernel void mnist_dw(device const float *x [[buffer(0)]],"
     " device const float *dy [[buffer(1)]], device float *dw [[buffer(2)]],"
     " uint2 p [[thread_position_in_grid]]) {"
     " float sum = 0.0f;"
     " for (uint t = 0; t < 100; ++t)"
     "   sum += x[t*784+p.x] * dy[t*128+p.y];"
     " dw[p.x*128+p.y] = sum;"
     "}\n"
     "kernel void mnist_dw4(device const float4 *x [[buffer(0)]],"
     " device const float4 *dy [[buffer(1)]], device float4 *dw [[buffer(2)]],"
     " uint2 p [[thread_position_in_grid]]) {"
     " float4 a = 0.0f, b = 0.0f, c = 0.0f, d = 0.0f;"
     " for (uint t = 0; t < 100; ++t) {"
     "   float4 v = x[t*196+p.y], g = dy[t*32+p.x];"
     "   a += v.x*g; b += v.y*g; c += v.z*g; d += v.w*g;"
     " }"
     " uint i = p.y*4*32+p.x;"
     " dw[i] = a; dw[i+32] = b; dw[i+64] = c; dw[i+96] = d;"
     "}\n"
     // Mirror NEON's four independent lanes and pairwise vaddvq_f32.
     "inline float reduce4(float4 v) { return (v.x+v.y)+(v.z+v.w); }\n"
     "kernel void mnist_forward(device const float4 *x [[buffer(0)]],"
     " device const float4 *w [[buffer(1)]], device float *y [[buffer(2)]],"
     " uint2 p [[thread_position_in_grid]]) {"
     " float4 sum = 0.0f;"
     " for (uint t = 0; t < 196; ++t)"
     "   sum += x[p.y*196+t] * w[p.x*196+t];"
     " y[p.y*128+p.x] = reduce4(sum);"
     "}\n"
     "kernel void mnist_forward2(device const float4 *x [[buffer(0)]],"
     " device const float4 *w [[buffer(1)]], device float2 *y [[buffer(2)]],"
     " uint2 p [[thread_position_in_grid]]) {"
     " float4 a = 0.0f, b = 0.0f, c = 0.0f, d = 0.0f;"
     " for (uint t = 0; t < 196; ++t) {"
     "   uint i = p.y*392+t, j = p.x*392+t;"
     "   float4 x0 = x[i], x1 = x[i+196], w0 = w[j], w1 = w[j+196];"
     "   a += x0*w0; b += x0*w1; c += x1*w0; d += x1*w1;"
     " }"
     " uint dst = p.y*128+p.x;"
     " y[dst] = float2(reduce4(a), reduce4(b));"
     " y[dst+64] = float2(reduce4(c), reduce4(d));"
     "}";

static void fail(NSString *stage, NSError *error) {
    NSLog(@"Metal training failed at %@ (%@)", stage, error);
    exit(EXIT_FAILURE);
}

// Timings are per process, with one call per direction per MLP batch.
// GPU execution overlaps the host commit/wait interval.
typedef struct {
    int calls;
    int64_t input, encode, wait, output;
    double gpu;
} DispatchTimes;

static DispatchTimes timesByPass[2];

static void reportTimes(void) {
    for (int i = 0; i < 2; ++i) {
        DispatchTimes t = timesByPass[i];
        int n = t.calls - 20;
        if (n <= 0) continue;
        double scale = 1.0 / (1000.0 * n);
        fprintf(stderr, "dispatch.%s samples=%d input_us=%.3f encode_us=%.3f "
                "commit_wait_us=%.3f output_us=%.3f gpu_us=%.3f\n",
                i ? "forward" : "dw1", n, t.input*scale, t.encode*scale,
                t.wait*scale, t.output*scale, t.gpu*1e6/n);
    }
}

// The synchronous passes can reuse all three buffers. The weight matrix
// is the forward input and its gradient is the backward output.
static void dispatch(float *out, const float *x, const float *rhs, int forward) {
    static int tiled, forwardTile, profile;
    static id<MTLCommandQueue> queue;
    static id<MTLComputePipelineState> backwardPipeline, forwardPipeline;
    static id<MTLBuffer> inputs, activations, weights;
    @autoreleasepool {
        @synchronized (source) {
            if (!backwardPipeline) {
                const char *timing = getenv("MT_TRAIN_PROFILE");
                profile = timing && !strcmp(timing, "1");
                if (profile) atexit(reportTimes);
                id<MTLDevice> device = MTLCreateSystemDefaultDevice();
                queue = [device newCommandQueue];
                if (!queue) fail(@"device or queue", nil);
                MTLCompileOptions *options = [MTLCompileOptions new];
                options.mathMode = MTLMathModeSafe;
                options.mathFloatingPointFunctions = MTLMathFloatingPointFunctionsPrecise;
                NSError *error = nil;
                id<MTLLibrary> lib = [device newLibraryWithSource:source options:options error:&error];
                const char *mode = getenv("MT_TRAIN_TILE");
                tiled = !mode || strcmp(mode, "1") != 0;
                id<MTLFunction> fn = [lib newFunctionWithName:(tiled ? @"mnist_dw4" : @"mnist_dw")];
                if (!fn) fail(@"shader compilation", error);
                backwardPipeline = [device newComputePipelineStateWithFunction:fn error:&error];
                if (!backwardPipeline) fail(@"backward pipeline", error);
                const char *size = getenv("MT_TRAIN_FORWARD_TILE");
                forwardTile = size && !strcmp(size, "2") ? 2 : 1;
                fn = [lib newFunctionWithName:(forwardTile == 2 ? @"mnist_forward2" : @"mnist_forward")];
                if (!fn) fail(@"forward function", error);
                forwardPipeline = [device newComputePipelineStateWithFunction:fn error:&error];
                if (!forwardPipeline) fail(@"forward pipeline", error);
                inputs = [device newBufferWithLength:100*784*sizeof(float) options:MTLResourceStorageModeShared];
                activations = [device newBufferWithLength:100*128*sizeof(float) options:MTLResourceStorageModeShared];
                weights = [device newBufferWithLength:784*128*sizeof(float) options:MTLResourceStorageModeShared];
                if (!inputs || !activations || !weights) fail(@"buffer allocation", nil);
            }
            id<MTLBuffer> right = forward ? weights : activations;
            id<MTLBuffer> result = forward ? activations : weights;
            DispatchTimes *times = &timesByPass[forward];
            int measure = profile && ++times->calls > 20;
            int64_t start = measure ? mt455_now_ns() : 0;
            memcpy(inputs.contents, x, inputs.length);
            memcpy(right.contents, rhs, right.length);
            int64_t copied = measure ? mt455_now_ns() : 0;
            id<MTLCommandBuffer> command = [queue commandBuffer];
            id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
            if (!encoder) fail(@"encoder", nil);
            [encoder setComputePipelineState:(forward ? forwardPipeline : backwardPipeline)];
            [encoder setBuffer:inputs offset:0 atIndex:0];
            [encoder setBuffer:right offset:0 atIndex:1];
            [encoder setBuffer:result offset:0 atIndex:2];
            MTLSize grid = forward ? MTLSizeMake(128/forwardTile,100/forwardTile,1)
                                   : tiled ? MTLSizeMake(32,196,1) : MTLSizeMake(784,128,1);
            MTLSize group = (forward || tiled) ? MTLSizeMake(32,4,1) : MTLSizeMake(16,8,1);
            [encoder dispatchThreads:grid threadsPerThreadgroup:group];
            [encoder endEncoding];
            int64_t encoded = measure ? mt455_now_ns() : 0;
            [command commit];
            [command waitUntilCompleted];
            if (command.status != MTLCommandBufferStatusCompleted) fail(@"dispatch", command.error);
            int64_t completed = measure ? mt455_now_ns() : 0;
            memcpy(out, result.contents, result.length);
            if (measure) {
                times->input += copied - start;
                times->encode += encoded - copied;
                times->wait += completed - encoded;
                times->output += mt455_now_ns() - completed;
                times->gpu += command.GPUEndTime - command.GPUStartTime;
            }
            static int reported[2];
            if (!reported[forward]) {
                fprintf(stderr, "metal.%s=completed tile=%d device=%s\n",
                        forward ? "forward" : "dw1", forward ? forwardTile : tiled ? 4 : 1,
                        queue.device.name.UTF8String);
                reported[forward] = 1;
            }
        }
    }
}

void mt_metal_mnist_dw(float *out, const float *x, const float *dy) {
    dispatch(out, x, dy, 0);
}

void mt_metal_mnist_forward(float *out, const float *x, const float *weights) {
    dispatch(out, x, weights, 1);
}
