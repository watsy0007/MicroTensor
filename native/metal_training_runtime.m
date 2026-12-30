#import "metal_training.h"
#include "storage.h"
#include "training_silu_index.h"
#include <stdlib.h>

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
    id<MTLComputePipelineState> _matmul, _matmul2, _trainingOp, _forward, _dw, _silu, _logits, _calibrated;
    id<MTLComputePipelineState> _ce, _outputGrad, _hiddenGrad, _hiddenBias, _logScan, _adam;
    id<MTLBuffer> _arena, _table, _logTable;
    NSUInteger _offset[MTTrainCount], _elements[MTTrainCount], _batch, _width;
}

- (instancetype)initWithForwardTile:(int)forwardTile backwardTile:(int)backwardTile {
    self = [super init];
    if (!self) return nil;
    if ((forwardTile != 1 && forwardTile != 2 && forwardTile != 4) || (backwardTile != 1 && backwardTile != 4))
        fail(@"tile selection", nil);
    _batch = mt_training_batch();
    _width = mt_training_width();
    _elements[MTTrainX] = _batch*784;
    _elements[MTTrainW] = _elements[MTTrainDW] = 784*_width;
    _elements[MTTrainY] = _elements[MTTrainDY] = _batch*_width;
    _forwardTile = forwardTile;
    _backwardTile = backwardTile;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    _queue = [device newCommandQueue];
    if (!_queue) fail(@"device or queue", nil);
    MTLCompileOptions *options = [MTLCompileOptions new];
    options.preprocessorMacros = @{@"MT_BATCH": @(_batch), @"MT_WIDTH": @(_width)};
    options.mathMode = MTLMathModeSafe;
    options.mathFloatingPointFunctions = MTLMathFloatingPointFunctionsPrecise;
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:@MT_TRAINING_SOURCE
                                                 options:options error:&error];
    if (!library) fail(@"shader compilation", error);
    _trainingOp = pipeline(library, @"training_op");
    _matmul = pipeline(library, @"training_matmul");
    _matmul2 = pipeline(library, @"training_matmul2");
    _forward = pipeline(library, forwardTile == 4 ? @"mnist_forward4" :
                                 forwardTile == 2 ? @"mnist_forward2" : @"mnist_forward");
    _dw = pipeline(library, backwardTile == 4 ? @"mnist_dw4" : @"mnist_dw");

    _silu = pipeline(library, @"mnist_silu");
    _calibrated = pipeline(library, @"mnist_silu_calibrated");
    _logits = pipeline(library, @"mnist_logits");
    _ce = pipeline(library, @"mnist_cross_entropy");
    _outputGrad = pipeline(library, @"mnist_output_grad");
    _hiddenGrad = pipeline(library, @"mnist_hidden_grad");
    _hiddenBias = pipeline(library, @"mnist_hidden_bias");
    _adam = pipeline(library, @"mnist_adam");
    _logScan = pipeline(library, @"mnist_log_scan");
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
        bytes += _elements[i] * sizeof(float);
    }
    _arena = [self newArenaWithLength:bytes];
}

- (float *)contents:(MTTrainTensor)tensor {
    if (!_arena) [self prepareStaging];
    return (float *)((char *)_arena.contents + _offset[tensor]);
}

- (NSUInteger)lengthInBytes:(MTTrainTensor)tensor {
    return _elements[tensor] * sizeof(float);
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

- (BOOL)encodeMatmul:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                left:(NSUInteger)a right:(NSUInteger)b output:(NSUInteger)out
                rank:(int64_t)rank inner:(int64_t)k dimensions:(const int64_t *)dims
         leftStrides:(const int64_t *)sa rightStrides:(const int64_t *)sb {
    MTTrainingMatmul d;
    if (!mt_training_matmul_plan(&d, arena.length/sizeof(float), a,b,out,rank,k,dims,sa,sb))
        fail(@"invalid training matmul layout", nil);
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"matmul encoder", nil);
    BOOL tiled = self.useMatmulTiles && mt_training_can_tile2(&d);
    NSUInteger tile = tiled ? 2 : 1;
    [encoder setComputePipelineState:(tiled ? _matmul2 : _matmul)];
    [encoder setBuffer:arena offset:0 atIndex:0];
    [encoder setBytes:&d length:sizeof(d) atIndex:1];
    [encoder dispatchThreads:MTLSizeMake(d.dims[rank-1]/tile,d.dims[rank-2]/tile,d.batches)
      threadsPerThreadgroup:MTLSizeMake(16,8,1)];
    [encoder endEncoding];
    return tiled;
}

- (void)encodeTrainingOp:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                    code:(const int64_t *)code offsets:(const NSUInteger *)offsets {
    MTTrainingOp d[2];
    NSUInteger capacity = arena.length/sizeof(float);
    if (!mt_training_op_plan(d,code,capacity,offsets[0],offsets[1],offsets[2]))
        fail(@"invalid training operation layout", nil);
    int fused = mt_training_fused(code[0]);
    if (fused && (!mt_training_right_product(code) ||
        !mt_training_op_plan(d+1,code+6+3*d->rank,capacity,offsets[0],offsets[3],offsets[4])))
        fail(@"invalid fused product layout", nil);
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"training operation encoder", nil);
    [encoder setComputePipelineState:_trainingOp];
    [encoder setBuffer:arena offset:0 atIndex:0];
    [encoder setBytes:d length:(fused ? sizeof(d) : sizeof(*d)) atIndex:1];
    [encoder dispatchThreads:MTLSizeMake(d->count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [encoder endEncoding];
}

- (void)encodePass:(id<MTLCommandBuffer>)command forward:(BOOL)forward
             arena:(id<MTLBuffer>)arena input:(const float *)x
             right:(const float *)rhs result:(float *)out {
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"encoder", nil);
    [encoder setComputePipelineState:(forward ? _forward : _dw)];
    [encoder setBuffer:arena offset:checkedOffset(arena,x,_elements[MTTrainX]) atIndex:0];
    [encoder setBuffer:arena offset:checkedOffset(arena,rhs,_elements[forward ? MTTrainW : MTTrainDY]) atIndex:1];
    [encoder setBuffer:arena offset:checkedOffset(arena,out,_elements[forward ? MTTrainY : MTTrainDW]) atIndex:2];
    BOOL tiled = _backwardTile == 4;
    MTLSize grid = forward ? MTLSizeMake(_width/_forwardTile,(_batch+_forwardTile-1)/_forwardTile,1)
                           : tiled ? MTLSizeMake(_width/4,196,1) : MTLSizeMake(784,_width,1);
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

    [self encodeSiLU:command arena:arena tensors:t count:_batch*_width];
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
    [act setBuffer:arena offset:checkedOffset(arena,t->b1,_width) atIndex:1];
    [act setBuffer:arena offset:checkedOffset(arena,t->exponential,count) atIndex:2];
    [act setBuffer:arena offset:checkedOffset(arena,t->denominator,count) atIndex:3];
    if (_table) [act setBuffer:_table offset:0 atIndex:4];
    [act dispatchThreads:MTLSizeMake(count,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [act endEncoding];
}

// The first projection must have completed before the CPU touches the arena.
- (void)applyHostSiLU:(id<MTLBuffer>)arena tensors:(const MTTrainingMLP *)t {
    checkedOffset(arena,t->hidden,_batch*_width);
    checkedOffset(arena,t->b1,_width);
    checkedOffset(arena,t->exponential,_batch*_width);
    checkedOffset(arena,t->denominator,_batch*_width);
    mt_training_silu(t->hidden, t->b1, t->exponential, t->denominator);
}

- (void)encodeLogits:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
             tensors:(const MTTrainingMLP *)t {
    id<MTLComputeCommandEncoder> output = [command computeCommandEncoder];
    if (!output) fail(@"logits encoder", nil);
    [output setComputePipelineState:_logits];
    [output setBuffer:arena offset:checkedOffset(arena,t->hidden,_batch*_width) atIndex:0];
    [output setBuffer:arena offset:checkedOffset(arena,t->w2,10*_width) atIndex:1];
    [output setBuffer:arena offset:checkedOffset(arena,t->b2,10) atIndex:2];
    [output setBuffer:arena offset:checkedOffset(arena,t->projection,_batch*10) atIndex:3];
    [output setBuffer:arena offset:checkedOffset(arena,t->logits,_batch*10) atIndex:4];
    [output dispatchThreads:MTLSizeMake(_batch*10,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [output endEncoding];
}

- (void)loadLogTable:(NSData *)data {
    if (data.length != MTLogTableBytes) fail(@"invalid loss log table", nil);
    _logTable = [_queue.device newBufferWithBytes:data.bytes length:data.length
                                         options:MTLResourceStorageModeShared];
    if (!_logTable) fail(@"loss log table allocation", nil);
}

- (void)scanLog:(id<MTLBuffer>)out base:(uint32_t)base count:(NSUInteger)n {
    if (!_logTable || n > out.length/sizeof(float)) fail(@"log scan buffers", nil);
    id<MTLCommandBuffer> command = [self commandBuffer];
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder) fail(@"log scan encoder", nil);
    [encoder setComputePipelineState:_logScan];
    [encoder setBuffer:out offset:0 atIndex:0];
    [encoder setBuffer:_logTable offset:0 atIndex:1];
    [encoder setBytes:&base length:sizeof(base) atIndex:2];
    [encoder dispatchThreads:MTLSizeMake(n,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [encoder endEncoding];
    [self finish:command];
}

- (void)encodeBackward:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
               tensors:(const MTTrainingBackward *)t {
    if (!_table || !_logTable) fail(@"missing backward calibration", nil);
    id<MTLComputeCommandEncoder> enc = [command computeCommandEncoder];
    if (!enc) fail(@"backward encoder", nil);
    // Serial dispatches share one tracked arena. Each barrier publishes the
    // in-place result before its next reader or writer.
    [enc setComputePipelineState:_ce];
    [enc setBuffer:arena offset:checkedOffset(arena,t->logits,_batch*10) atIndex:0];
    [enc setBuffer:arena offset:checkedOffset(arena,t->target,_batch*10) atIndex:1];
    [enc setBuffer:arena offset:checkedOffset(arena,t->rows,_batch) atIndex:2];
    [enc setBuffer:_table offset:0 atIndex:3];
    [enc setBuffer:_logTable offset:0 atIndex:4];
    [enc dispatchThreads:MTLSizeMake(_batch,1,1) threadsPerThreadgroup:MTLSizeMake(32,1,1)];
    [enc memoryBarrierWithScope:MTLBarrierScopeBuffers];

    [enc setComputePipelineState:_outputGrad];
    [enc setBuffer:arena offset:checkedOffset(arena,t->hidden,_batch*_width) atIndex:0];
    [enc setBuffer:arena offset:checkedOffset(arena,t->logits,_batch*10) atIndex:1];
    [enc setBuffer:arena offset:checkedOffset(arena,t->dw2,10*_width) atIndex:3];
    [enc setBuffer:arena offset:checkedOffset(arena,t->db2,10) atIndex:4];
    [enc setBuffer:arena offset:checkedOffset(arena,t->loss,1) atIndex:5];
    [enc dispatchThreads:MTLSizeMake(10*_width,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc memoryBarrierWithScope:MTLBarrierScopeBuffers];

    [enc setComputePipelineState:_hiddenGrad];
    [enc setBuffer:arena offset:checkedOffset(arena,t->w2,10*_width) atIndex:2];
    [enc setBuffer:arena offset:checkedOffset(arena,t->e,_batch*_width) atIndex:3];
    [enc setBuffer:arena offset:checkedOffset(arena,t->den,_batch*_width) atIndex:4];
    [enc dispatchThreads:MTLSizeMake(_batch*_width,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc memoryBarrierWithScope:MTLBarrierScopeBuffers];

    [enc setComputePipelineState:_hiddenBias];
    [enc setBuffer:arena offset:checkedOffset(arena,t->db1,_width) atIndex:1];
    [enc dispatchThreads:MTLSizeMake(_width,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];
    [enc endEncoding];
    [self encodePass:command forward:NO arena:arena input:t->x right:t->hidden result:t->dw1];
}

- (void)encodeOptimizer:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                tensors:(float *const *)p options:(MTAdamOptions)options invalid:(id<MTLBuffer>)invalid {
    const NSUInteger sizes[] = {_width*784,_width,10*_width,10,1,1};
    struct { uint32_t offset[33]; MTAdamOptions options; } args = {.options = options};
    for (int i=0; i<33; ++i) {
        int slot = i < 28 ? i%14 : i == 28 ? 4 : i-29;
        NSUInteger count = sizes[slot < 6 ? slot : (slot-6)%4];
        NSUInteger offset = checkedOffset(arena,p[i],count) / sizeof(float);
        if (offset > UINT32_MAX-count) fail(@"optimizer offset", nil);
        args.offset[i] = (uint32_t)offset;
    }
    id<MTLComputeCommandEncoder> encoder = [command computeCommandEncoder];
    if (!encoder || invalid.length < sizeof(uint32_t)) fail(@"optimizer encoder", nil);
    *(uint32_t *)invalid.contents = 0;
    [encoder setComputePipelineState:_adam];
    [encoder setBuffer:arena offset:0 atIndex:0];
    [encoder setBytes:&args length:sizeof(args) atIndex:1];
    [encoder setBuffer:invalid offset:0 atIndex:2];
    [encoder dispatchThreads:MTLSizeMake(_width*784+_width+10*_width+10,1,1)
      threadsPerThreadgroup:MTLSizeMake(256,1,1)];
    [encoder endEncoding];
}

- (void)finish:(id<MTLCommandBuffer>)command {
    [command commit];
    [command waitUntilCompleted];
    if (command.status != MTLCommandBufferStatusCompleted) fail(@"dispatch", command.error);
    ++_completedCommands;
}
@end
