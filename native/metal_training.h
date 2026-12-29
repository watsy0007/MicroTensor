#ifndef MT_METAL_TRAINING_H
#define MT_METAL_TRAINING_H

// Synchronous hybrid adapters for the existing CPU session.
void mt_metal_mnist_dw(float *, const float *, const float *);
void mt_metal_mnist_forward(float *, const float *, const float *);

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

typedef enum { MTTrainX, MTTrainW, MTTrainY, MTTrainDY, MTTrainDW, MTTrainCount } MTTrainTensor;

// One owner per runtime. CPU views remain valid until the runtime is released.
// Finish outstanding GPU work before accessing them from the CPU.
@interface MTTrainingRuntime : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithForwardTile:(int)forwardTile backwardTile:(int)backwardTile;
@property(nonatomic, readonly) int forwardTile, backwardTile;
- (float *)contents:(MTTrainTensor)tensor;
- (NSUInteger)lengthInBytes:(MTTrainTensor)tensor;
- (id<MTLCommandBuffer>)commandBuffer;
- (void)encodeForward:(id<MTLCommandBuffer>)command;
- (void)encodeDW:(id<MTLCommandBuffer>)command;
- (id<MTLBuffer>)newArenaWithLength:(NSUInteger)bytes;
- (void)encodePass:(id<MTLCommandBuffer>)command forward:(BOOL)forward
             arena:(id<MTLBuffer>)arena input:(const float *)x
             right:(const float *)rhs result:(float *)out;
- (void)finish:(id<MTLCommandBuffer>)command;
@end
#endif
#endif
