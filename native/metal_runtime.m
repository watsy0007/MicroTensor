#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "metal_runtime.h"
#include <stdlib.h>
#include <stdint.h>
#include <unistd.h>
struct MTMetal { void *device, *queue, *pipeline; };
struct MTMetalBuffer { void *object; size_t bytes; };
MTMetal *mt_metal_create(void) {
    @autoreleasepool {
        id<MTLDevice> d = MTLCreateSystemDefaultDevice();
        if (!d) return NULL;
        id<MTLCommandQueue> q = [d newCommandQueue];
        NSError *error = nil;
        id<MTLLibrary> lib = [d newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal;\nkernel void add_one(device float *x [[buffer(0)]], uint i [[thread_position_in_grid]]) { x[i] += 1.0f; }" options:nil error:&error];
        id<MTLFunction> f = [lib newFunctionWithName:@"add_one"];
        if (!q || !f) { NSLog(@"Metal init: %@", error); return NULL; }
        id<MTLComputePipelineState> p = [d newComputePipelineStateWithFunction:f error:&error];
        if (!p) { NSLog(@"Metal pipeline: %@", error); return NULL; }
        MTMetal *c = calloc(1, sizeof *c);
        if (!c) return NULL;
        c->device = (__bridge_retained void *)d;
        c->queue = (__bridge_retained void *)q;
        c->pipeline = (__bridge_retained void *)p;
        return c;
    }
}
void mt_metal_destroy(MTMetal *c) {
    if (!c) return;
    @autoreleasepool { (void)CFBridgingRelease(c->pipeline); (void)CFBridgingRelease(c->queue); (void)CFBridgingRelease(c->device); free(c); }
}
static MTMetalBuffer *wrap(id<MTLBuffer> b, size_t n) {
    if (!b) return NULL;
    MTMetalBuffer *r = calloc(1, sizeof *r);
    if (r) { r->object = (__bridge_retained void *)b; r->bytes = n; }
    return r;
}
MTMetalBuffer *mt_metal_buffer_alloc(MTMetal *c, size_t n) {
    if (!c || !n) return NULL;
    @autoreleasepool { id<MTLDevice> d = (__bridge id)c->device; if (n > d.maxBufferLength) return NULL; return wrap([d newBufferWithLength:n options:MTLResourceStorageModeShared], n); }
}
MTMetalBuffer *mt_metal_buffer_wrap(MTMetal *c, void *ptr, size_t n) {
    long page = sysconf(_SC_PAGESIZE);
    if (!c || !ptr || !n || page <= 0 || (uintptr_t)ptr % page || n % page) return NULL;
    @autoreleasepool { id<MTLDevice> d = (__bridge id)c->device; if (n > d.maxBufferLength) return NULL; return wrap([d newBufferWithBytesNoCopy:ptr length:n options:MTLResourceStorageModeShared deallocator:nil], n); }
}
void *mt_metal_buffer_data(MTMetalBuffer *b) { return b ? [(__bridge id<MTLBuffer>)b->object contents] : NULL; }
void mt_metal_buffer_free(MTMetalBuffer *b) { if (b) { @autoreleasepool { (void)CFBridgingRelease(b->object); free(b); } } }
int mt_metal_add_one(MTMetal *c, MTMetalBuffer *b, size_t n, unsigned repeats) {
    if (!c || !b || !n || n > b->bytes / sizeof(float) || n > UINT32_MAX || !repeats) return -1;
    @autoreleasepool {
        id<MTLCommandQueue> q = (__bridge id)c->queue;
        id<MTLComputePipelineState> p = (__bridge id)c->pipeline;
        id<MTLBuffer> buffer = (__bridge id)b->object;
        if (buffer.device != q.device) return -1;
        id<MTLCommandBuffer> cmd = [q commandBuffer];
        if (!cmd) return -1;
        for (unsigned i=0; i<repeats; ++i) {
            id<MTLComputeCommandEncoder> e = [cmd computeCommandEncoder];
            if (!e) return -1;
            [e setComputePipelineState:p]; [e setBuffer:buffer offset:0 atIndex:0];
            [e dispatchThreads:MTLSizeMake(n,1,1) threadsPerThreadgroup:MTLSizeMake(p.threadExecutionWidth,1,1)];
            [e endEncoding];
        }
        [cmd commit]; [cmd waitUntilCompleted];
        if (cmd.status != MTLCommandBufferStatusCompleted) { NSLog(@"Metal execution: %@", cmd.error); return -1; }
        return 0;
    }
}
