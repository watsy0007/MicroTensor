#import "metal_training.h"
#include "storage.h"
#include "training_silu_index.h"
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
    id<MTLComputePipelineState> _forward, _dw, _silu, _logits, _calibrated;
    id<MTLBuffer> _arena, _table;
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

    _silu = pipeline(library, @"mnist_silu");
    _calibrated = pipeline(library, @"mnist_silu_calibrated");
    _logits = pipeline(library, @"mnist_logits");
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

static NSUInteger checkedOffset(id<MTLBuffer> buffer, const float *p, NSUInteger count) {
    uintptr_t offset = (uintptr_t)p - (uintptr_t)buffer.contents;
    if (offset % 16 || offset > buffer.length ||
        count * sizeof(float) > buffer.length - offset)
        fail(@"unaligned or out-of-bounds training tensor", nil);
    return offset;
}

- (void)encodePass:(id<MTLCommandBuffer>)command forward:(BOOL)forward
             arena:(id<MTLBuffer>)arena input:(const float *)x
             right:(const float *)rhs result:(float *)out {
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"encoder", nil);
    [encoder setComputePipelineState:(forward ? _forward : _dw)];
    [encoder setBuffer:arena offset:checkedOffset(arena,x,elements[MTTrainX]) atIndex:0];
    [encoder setBuffer:arena offset:checkedOffset(arena,rhs,elements[forward ? MTTrainW : MTTrainDY]) atIndex:1];
    [encoder setBuffer:arena offset:checkedOffset(arena,out,elements[forward ? MTTrainY : MTTrainDW]) atIndex:2];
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

- (void)encodeMLP:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
          tensors:(const MTTrainingMLP *)t {
    [self encodePass:command forward:YES arena:arena input:t->x right:t->w1 result:t->hidden];

    [self encodeSiLU:command arena:arena tensors:t count:100*128];
    [self encodeLogits:command arena:arena tensors:t];
}

- (BOOL)loadSiLUTable:(NSData *)data {
    uint32_t count = 0;
    if (data.length < sizeof(count)) fail(@"missing SiLU table", nil);
    [data getBytes:&count length:sizeof(count)];
    BOOL indexed = count == MT_SILU_INDEX_TAG;
    if (indexed) {
        if (data.length % sizeof(count) || !mt_silu_index_valid(data.bytes, data.length/sizeof(count)))
            fail(@"invalid SiLU index", nil);
    } else if (count > MT_SILU_LIMIT || data.length != (1 + 3*(NSUInteger)count)*sizeof(count))
        fail(@"invalid SiLU table", nil);
    _table = [_queue.device newBufferWithBytes:data.bytes length:data.length
                                      options:MTLResourceStorageModeShared];
    if (!_table) fail(@"SiLU table allocation", nil);
    return indexed;
}

- (void)encodeSiLU:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
           tensors:(const MTTrainingMLP *)t count:(NSUInteger)count {
    id<MTLComputeCommandEncoder> act = [command computeCommandEncoder];
    if (!act) fail(@"SiLU encoder", nil);
    [act setComputePipelineState:(_table ? _calibrated : _silu)];
    [act setBuffer:arena offset:checkedOffset(arena,t->hidden,count) atIndex:0];
    [act setBuffer:arena offset:checkedOffset(arena,t->b1,128) atIndex:1];
    [act setBuffer:arena offset:checkedOffset(arena,t->exponential,count) atIndex:2];
    [act setBuffer:arena offset:checkedOffset(arena,t->denominator,count) atIndex:3];
    if (_table) [act setBuffer:_table offset:0 atIndex:4];
    [act dispatchThreads:MTLSizeMake(count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [act endEncoding];
}

// The first projection must have completed before the CPU touches the arena.
- (void)applyHostSiLU:(id<MTLBuffer>)arena tensors:(const MTTrainingMLP *)t {
    checkedOffset(arena,t->hidden,100*128);
    checkedOffset(arena,t->b1,128);
    checkedOffset(arena,t->exponential,100*128);
    checkedOffset(arena,t->denominator,100*128);
    mt_training_silu(t->hidden, t->b1, t->exponential, t->denominator);
}

- (void)encodeLogits:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
             tensors:(const MTTrainingMLP *)t {
    id<MTLComputeCommandEncoder> output = [command computeCommandEncoder];
    if (!output) fail(@"logits encoder", nil);
    [output setComputePipelineState:_logits];
    [output setBuffer:arena offset:checkedOffset(arena,t->hidden,100*128) atIndex:0];
    [output setBuffer:arena offset:checkedOffset(arena,t->w2,10*128) atIndex:1];
    [output setBuffer:arena offset:checkedOffset(arena,t->b2,10) atIndex:2];
    [output setBuffer:arena offset:checkedOffset(arena,t->projection,100*10) atIndex:3];
    [output setBuffer:arena offset:checkedOffset(arena,t->logits,100*10) atIndex:4];
    [output dispatchThreads:MTLSizeMake(100*10,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [output endEncoding];
}

- (void)finish:(id<MTLCommandBuffer>)command {
    [command commit];
    [command waitUntilCompleted];
    if (command.status != MTLCommandBufferStatusCompleted) fail(@"dispatch", command.error);
}
@end
