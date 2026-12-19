#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "metal_runtime.h"
#include <stdlib.h>
#include <stdint.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
struct MTMetal { void *device, *queue, *pipeline; size_t live, peak, count; int profile; };
struct MTMetalBuffer { void *object; size_t bytes; MTMetal *owner; };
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
        c->profile = getenv("MT_METAL_PROFILE") && strcmp(getenv("MT_METAL_PROFILE"), "1") == 0;
        c->device = (__bridge_retained void *)d;
        c->queue = (__bridge_retained void *)q;
        c->pipeline = (__bridge_retained void *)p;
        return c;
    }
}
void mt_metal_destroy(MTMetal *c) {
    if (!c) return;
    if (c->profile) fprintf(stderr, "metal_release live_bytes=%zu peak_bytes=%zu live_buffers=%zu device_bytes=%llu\n", c->live, c->peak, c->count, (unsigned long long)[(__bridge id<MTLDevice>)c->device currentAllocatedSize]);
    @autoreleasepool { (void)CFBridgingRelease(c->pipeline); (void)CFBridgingRelease(c->queue); (void)CFBridgingRelease(c->device); free(c); }
}
static MTMetalBuffer *wrap(MTMetal *c, id<MTLBuffer> b, size_t n) {
    if (!b) return NULL;
    MTMetalBuffer *r = calloc(1, sizeof *r);
    if (r) { r->object = (__bridge_retained void *)b; r->bytes = n; r->owner = c; c->live += n; c->count++; if (c->live > c->peak) c->peak = c->live; }
    return r;
}
MTMetalBuffer *mt_metal_buffer_alloc(MTMetal *c, size_t n) {
    if (!c || !n) return NULL;
    @autoreleasepool { id<MTLDevice> d = (__bridge id)c->device; if (n > d.maxBufferLength) return NULL; return wrap(c, [d newBufferWithLength:n options:MTLResourceStorageModeShared], n); }
}
MTMetalBuffer *mt_metal_buffer_wrap(MTMetal *c, void *ptr, size_t n) {
    long page = sysconf(_SC_PAGESIZE);
    if (!c || !ptr || !n || page <= 0 || (uintptr_t)ptr % page || n % page) return NULL;
    @autoreleasepool { id<MTLDevice> d = (__bridge id)c->device; if (n > d.maxBufferLength) return NULL; return wrap(c, [d newBufferWithBytesNoCopy:ptr length:n options:MTLResourceStorageModeShared deallocator:nil], n); }
}
MTMetalBuffer *mt_metal_buffer_file(MTMetal *c, int fd, size_t n) {
    const char *mode = getenv("MT_METAL_WEIGHTS");
    if (mode && strcmp(mode, "copy") == 0) return NULL;
    long page = sysconf(_SC_PAGESIZE);
    if (!c || fd < 0 || !n || page <= 0 || n > SIZE_MAX-(size_t)page+1) return NULL;
    size_t rounded = ((n+(size_t)page-1)/(size_t)page)*(size_t)page;
    @autoreleasepool {
        id<MTLDevice> d = (__bridge id)c->device;
        if (rounded > d.maxBufferLength) return NULL;
        void *p = mmap(NULL, rounded, PROT_READ|PROT_WRITE, MAP_PRIVATE, fd, 0);
        if (p == MAP_FAILED) return NULL;
        id<MTLBuffer> b = [d newBufferWithBytesNoCopy:p length:rounded options:MTLResourceStorageModeShared deallocator:^(void *address, NSUInteger length) { munmap(address,length); }];
        if (!b) { munmap(p,rounded); return NULL; }
        return wrap(c,b,n);
    }
}
void *mt_metal_buffer_data(MTMetalBuffer *b) { @autoreleasepool { return b ? [(__bridge id<MTLBuffer>)b->object contents] : NULL; } }
void mt_metal_buffer_free(MTMetalBuffer *b) { if (b) { b->owner->live -= b->bytes; b->owner->count--; @autoreleasepool { (void)CFBridgingRelease(b->object); free(b); } } }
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
