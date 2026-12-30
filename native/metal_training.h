#ifndef MT_METAL_TRAINING_H
#define MT_METAL_TRAINING_H

#include <string.h>
#include <stdint.h>

// M13.9 on M5: use 2x2 only for shapes that won all three paired trials.
// Unknown shapes and unrecognized overrides retain the scalar kernel.
static inline int mt_mnist_forward_tile(int batch, int width, const char *setting) {
    if (setting && *setting && strcmp(setting, "auto")) {
        if (!strcmp(setting, "2")) return 2;
        if (!strcmp(setting, "4")) return 4;
        return 1;
    }
    if (batch != 50 && batch != 100 && batch != 200) return 1;
    if (width == 256 || width == 512 || (width == 128 && batch == 200)) return 2;
    return 1;
}

// Return zero for ordinary CPU sessions and host-only operands.
int mt_lm_try_matmul(float *, const float *, const float *, int64_t, int64_t,
                     const int64_t *, const int64_t *, const int64_t *);

// Synchronous hybrid adapters for the existing CPU session.
void mt_metal_mnist_dw(float *, const float *, const float *);
void mt_metal_mnist_forward(float *, const float *, const float *);

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "training_matmul.h"
#include "training_ops.h"

typedef enum { MTTrainX, MTTrainW, MTTrainY, MTTrainDY, MTTrainDW, MTTrainCount } MTTrainTensor;

typedef struct {
    const float *x, *w1, *b1, *w2, *b2;
    float *hidden, *projection, *exponential, *denominator, *logits;
} MTTrainingMLP;

// FP32 bit patterns for [1,10], inclusive. Two log corrections per byte.
enum { MTLogFirst = 0x3f800000, MTLogCount = 0x41200000 - MTLogFirst + 1,
       MTLogTableBytes = (MTLogCount + 1) / 2 };
typedef struct {
    const float *x, *w2, *target, *e, *den;
    float *hidden, *logits, *rows, *loss, *dw1, *db1, *dw2, *db2;
} MTTrainingBackward;

typedef struct {
    float lr, b1, b2, eps, wd;
} MTAdamOptions;

// One owner per runtime. CPU views remain valid until the runtime is released.
// Finish outstanding GPU work before accessing them from the CPU.
@interface MTTrainingRuntime : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithForwardTile:(int)forwardTile backwardTile:(int)backwardTile;
@property(nonatomic, readonly) int forwardTile, backwardTile;
@property(nonatomic, readonly) uint64_t completedCommands;
- (float *)contents:(MTTrainTensor)tensor;
- (NSUInteger)lengthInBytes:(MTTrainTensor)tensor;
- (id<MTLCommandBuffer>)commandBuffer;
- (void)encodeForward:(id<MTLCommandBuffer>)command;
- (void)encodeDW:(id<MTLCommandBuffer>)command;
- (id<MTLBuffer>)newArenaWithLength:(NSUInteger)bytes;
// Dispatch a dense result from two strided views in one shared arena.
- (void)encodeMatmul:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                left:(NSUInteger)a right:(NSUInteger)b output:(NSUInteger)out
                rank:(int64_t)rank inner:(int64_t)k dimensions:(const int64_t *)dims
         leftStrides:(const int64_t *)sa rightStrides:(const int64_t *)sb;
- (void)encodeTrainingOp:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                    code:(const int64_t *)code left:(NSUInteger)a right:(NSUInteger)b
                  output:(NSUInteger)out;
- (void)encodePass:(id<MTLCommandBuffer>)command forward:(BOOL)forward
             arena:(id<MTLBuffer>)arena input:(const float *)x
             right:(const float *)rhs result:(float *)out;
- (void)encodeMLP:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
          tensors:(const MTTrainingMLP *)tensors;
- (BOOL)loadSiLUTable:(NSData *)data;
- (void)encodeSiLU:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
           tensors:(const MTTrainingMLP *)tensors count:(NSUInteger)count;
- (void)applyHostSiLU:(id<MTLBuffer>)arena tensors:(const MTTrainingMLP *)tensors;
- (void)encodeLogits:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
             tensors:(const MTTrainingMLP *)tensors;
- (void)loadLogTable:(NSData *)data;
- (void)scanLog:(id<MTLBuffer>)out base:(uint32_t)base count:(NSUInteger)n;
- (void)encodeBackward:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
               tensors:(const MTTrainingBackward *)t;
- (void)encodeOptimizer:(id<MTLCommandBuffer>)command arena:(id<MTLBuffer>)arena
                tensors:(float *const *)p options:(MTAdamOptions)options invalid:(id<MTLBuffer>)invalid;
- (void)finish:(id<MTLCommandBuffer>)command;
@end
#endif
#endif
