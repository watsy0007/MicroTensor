#import "metal_training.h"
#include <stdlib.h>

// Contiguous FP32 shapes: X[100,784], W[128,784], Y and dY[100,128],
// dW[784,128]. Keep primal and gradient lifetimes independent.
static const NSUInteger elements[MTTrainCount] = {
    [MTTrainX] = 100*784, [MTTrainW] = 128*784, [MTTrainY] = 100*128,
    [MTTrainDY] = 100*128, [MTTrainDW] = 784*128
};

static void fail(NSString *stage, NSError *error) {
    NSLog(@"Metal training failed at %@ (%@)", stage, error);
    exit(EXIT_FAILURE);
}

static id<MTLComputePipelineState> pipeline(id<MTLLibrary> library, NSString *name) {
    id<MTLFunction> fn = [library newFunctionWithName:name];
    if (!fn) fail(name, nil);
    NSError *error = nil;
    id<MTLComputePipelineState> state =
        [library.device newComputePipelineStateWithFunction:fn error:&error];
    if (!state) fail(name, error);
    return state;
}

@implementation MTTrainingRuntime {
    id<MTLCommandQueue> _queue;
    id<MTLComputePipelineState> _forward, _dw;
    id<MTLBuffer> _arena;
    NSUInteger _offset[MTTrainCount];
}

- (instancetype)initWithForwardTile:(int)forwardTile backwardTile:(int)backwardTile {
    self = [super init];
    if (!self) return nil;
    if ((forwardTile != 1 && forwardTile != 2) || (backwardTile != 1 && backwardTile != 4))
        fail(@"tile selection", nil);
    _forwardTile = forwardTile;
    _backwardTile = backwardTile;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    _queue = [device newCommandQueue];
    if (!_queue) fail(@"device or queue", nil);
    MTLCompileOptions *options = [MTLCompileOptions new];
    options.mathMode = MTLMathModeSafe;
    options.mathFloatingPointFunctions = MTLMathFloatingPointFunctionsPrecise;
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:@MT_TRAINING_SOURCE
                                                 options:options error:&error];
    if (!library) fail(@"shader compilation", error);
    _forward = pipeline(library, forwardTile == 2 ? @"mnist_forward2" : @"mnist_forward");
    _dw = pipeline(library, backwardTile == 4 ? @"mnist_dw4" : @"mnist_dw");

    return self;
}

- (id<MTLBuffer>)newArenaWithLength:(NSUInteger)bytes {
    id<MTLBuffer> buffer = [_queue.device newBufferWithLength:bytes options:MTLResourceStorageModeShared];
    if (!buffer) fail(@"tensor arena", nil);
    return buffer;
}

// Only standalone tests and staged dispatches need a private buffer.
- (void)prepareStaging {
    NSUInteger bytes = 0;
    for (int i = 0; i < MTTrainCount; ++i) {
        bytes = (bytes + 255) & ~(NSUInteger)255;
        _offset[i] = bytes;
        bytes += elements[i] * sizeof(float);
    }
    _arena = [self newArenaWithLength:bytes];
}

- (float *)contents:(MTTrainTensor)tensor {
    if (!_arena) [self prepareStaging];
    return (float *)((char *)_arena.contents + _offset[tensor]);
}

- (NSUInteger)lengthInBytes:(MTTrainTensor)tensor {
    return elements[tensor] * sizeof(float);
}

- (id<MTLCommandBuffer>)commandBuffer {
    id<MTLCommandBuffer> command = [_queue commandBuffer];
    if (!command) fail(@"command buffer", nil);
    return command;
}

static NSUInteger checkedOffset(id<MTLBuffer> buffer, const float *p, MTTrainTensor tensor) {
    uintptr_t offset = (uintptr_t)p - (uintptr_t)buffer.contents;
    if (offset % 16 || offset > buffer.length ||
        elements[tensor] * sizeof(float) > buffer.length - offset)
        fail(@"unaligned or out-of-bounds training tensor", nil);
    return offset;
}

- (void)encodePass:(id<MTLCommandBuffer>)command forward:(BOOL)forward
             arena:(id<MTLBuffer>)arena input:(const float *)x
             right:(const float *)rhs result:(float *)out {
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"encoder", nil);
    [encoder setComputePipelineState:(forward ? _forward : _dw)];
    [encoder setBuffer:arena offset:checkedOffset(arena,x,MTTrainX) atIndex:0];
    [encoder setBuffer:arena offset:checkedOffset(arena,rhs,forward ? MTTrainW : MTTrainDY) atIndex:1];
    [encoder setBuffer:arena offset:checkedOffset(arena,out,forward ? MTTrainY : MTTrainDW) atIndex:2];
    BOOL tiled = _backwardTile == 4;
    MTLSize grid = forward ? MTLSizeMake(128/_forwardTile,100/_forwardTile,1)
                           : tiled ? MTLSizeMake(32,196,1) : MTLSizeMake(784,128,1);
    MTLSize group = (forward || tiled) ? MTLSizeMake(32,4,1) : MTLSizeMake(16,8,1);
    [encoder dispatchThreads:grid threadsPerThreadgroup:group];
    [encoder endEncoding];
}

- (void)encodeForward:(id<MTLCommandBuffer>)command {
    if (!_arena) [self prepareStaging];
    [self encodePass:command forward:YES arena:_arena input:[self contents:MTTrainX]
               right:[self contents:MTTrainW] result:[self contents:MTTrainY]];
}

- (void)encodeDW:(id<MTLCommandBuffer>)command {
    if (!_arena) [self prepareStaging];
    [self encodePass:command forward:NO arena:_arena input:[self contents:MTTrainX]
               right:[self contents:MTTrainDY] result:[self contents:MTTrainDW]];
}

- (void)finish:(id<MTLCommandBuffer>)command {
    [command commit];
    [command waitUntilCompleted];
    if (command.status != MTLCommandBufferStatusCompleted) fail(@"dispatch", command.error);
}
@end
