#import "metal_training.h"
#include "clock.h"
#include "training_io.h"
#include "storage.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Timings are per process, with one call per direction per MLP batch.
// GPU execution overlaps the host commit/wait interval.
typedef struct {
    int calls;
    int64_t input, encode, wait, output, hostSiLU;
    double gpu;
} DispatchTimes;

static DispatchTimes timesByPass[4];
static int splitForward;
static double projectionGPU, siluGPU, logitsGPU;
static const char *gradientPass = "dw1";

static void reportTimes(void) {
    for (int i = 0; i < 4; ++i) {
        DispatchTimes t = timesByPass[i];
        int n = t.calls - 20;
        if (n <= 0) continue;
        if (splitForward && i == 1)
            fprintf(stderr, "forward_parts samples=%d gemm_us=%.3f silu_us=%.3f logits_us=%.3f\n",
                    n, projectionGPU*1e6/n, siluGPU*1e6/n, logitsGPU*1e6/n);
        double scale = 1.0 / (1000.0 * n);
        fprintf(stderr, "dispatch.%s samples=%d input_us=%.3f encode_us=%.3f "
                "commit_wait_us=%.3f output_us=%.3f gpu_us=%.3f host_silu_us=%.3f\n",
                i == 3 ? "step" : i == 2 ? "optimizer" : i ? "forward" : gradientPass, n, t.input*scale, t.encode*scale,
                t.wait*scale, t.output*scale, t.gpu*1e6/n, t.hostSiLU*scale);
    }
}

// All registry operations and synchronous dispatches share the class lock.
// A session owns its buffer until MicroHs closes all borrowed handles.
@interface MTSessionArena : NSObject
@property(nonatomic, strong) id<MTLBuffer> buffer, invalid;
@property(nonatomic) BOOL adaptiveGroups;
@property(nonatomic) uint64_t copies, reductions, elementwise, fused;
@property(nonatomic) uint64_t products, tiledProducts, batchedProducts, hostProducts, productCommands, productGroups;
@property(nonatomic) uint64_t forwards, gradients, fullForwards, backwards, updates, steps, commands;
@end
@implementation MTSessionArena
@end

static NSMutableArray<MTSessionArena *> *sessions;
static MTTrainingRuntime *runtime;
static int profile, hostSiLU;
static const char *activation = "metal";

static void prepareRuntime(void) {
    if (runtime) return;
    const char *mlp = getenv("MT_TRAIN_FULL_FORWARD");
    hostSiLU = mlp && !strcmp(mlp, "strict");
    const char *timing = getenv("MT_TRAIN_PROFILE");
    splitForward = timing && !strcmp(timing, "split") && !hostSiLU;
    profile = splitForward || (timing && !strcmp(timing, "1"));
    if (profile) atexit(reportTimes);
    const char *mode = getenv("MT_TRAIN_TILE");
    const char *size = getenv("MT_TRAIN_FORWARD_TILE");
    int ft = mt_mnist_forward_tile(mt_training_batch(), mt_training_width(), size);
    int bt = mode && !strcmp(mode, "1") ? 1 : 4;
    runtime = [[MTTrainingRuntime alloc] initWithForwardTile:ft backwardTile:bt];
    const char *tile = getenv("MT_TRAIN_MATMUL_TILE");
    runtime.useMatmulTiles = tile && !strcmp(tile,"2");
    fprintf(stderr, "metal.forward_tile=%d\n", runtime.forwardTile);
    const char *table = getenv("MT_TRAIN_SILU_TABLE");
    if (table && *table && mlp && !strcmp(mlp, "1")) {
        NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:table]];
        activation = [runtime loadSiLUTable:data] ? "indexed" : "calibrated";
        const char *logPath = getenv("MT_TRAIN_LOG_TABLE");
        if (mt_training_backward_enabled() && logPath)
            [runtime loadLogTable:[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:logPath]]];
    }
}

float *mt_training_arena_alloc(int64_t n) {
    if (n <= 0 || (uint64_t)n > SIZE_MAX / sizeof(float)) return NULL;
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            prepareRuntime();
            MTSessionArena *session = [MTSessionArena new];
            const char *group = getenv("MT_TRAIN_GROUP");
            session.adaptiveGroups = group && !strcmp(group,"adaptive");
            session.buffer = [runtime newArenaWithLength:n * sizeof(float)];
            if (!sessions) sessions = [NSMutableArray new];
            [sessions addObject:session];
            return memset(session.buffer.contents, 0, session.buffer.length);
        }
    }
}

void mt_training_arena_free(float *p) {
    if (!p) return;
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            for (NSUInteger i = 0; i < sessions.count; ++i) {
                MTSessionArena *session = sessions[i];
                if (session.buffer.contents != p) continue;
                fprintf(stderr, "metal.arena bytes=%zu direct_forward=%llu direct_dw1=%llu\n",
                        (size_t)session.buffer.length, (unsigned long long)session.forwards,
                        (unsigned long long)session.gradients);
                if (session.products || session.batchedProducts || session.hostProducts)
                    fprintf(stderr, "metal.matmul dense=%llu batched=%llu host=%llu\n",
                            (unsigned long long)session.products,
                            (unsigned long long)session.batchedProducts,
                            (unsigned long long)session.hostProducts);
                if (session.tiledProducts)
                    fprintf(stderr, "metal.tile2 products=%llu\n", (unsigned long long)session.tiledProducts);
                if (session.copies || session.reductions || session.elementwise)
                    fprintf(stderr, "metal.ops copies=%llu sums=%llu elementwise=%llu\n",
                            (unsigned long long)session.copies, (unsigned long long)session.reductions,
                            (unsigned long long)session.elementwise);
                if (session.fused)
                    fprintf(stderr, "metal.fused expressions=%llu\n", (unsigned long long)session.fused);
                if (session.productCommands)
                    fprintf(stderr, "metal.submissions commands=%llu groups=%llu\n",
                            (unsigned long long)session.productCommands,
                            (unsigned long long)session.productGroups);
                if (session.fullForwards)
                    fprintf(stderr, "metal.mlp steps=%llu silu=%s\n",
                            (unsigned long long)session.fullForwards, hostSiLU ? "cpu" : activation);
                if (session.backwards)
                    fprintf(stderr, "metal.backward steps=%llu\n", (unsigned long long)session.backwards);
                if (session.updates)
                    fprintf(stderr, "metal.optimizer steps=%llu\n", (unsigned long long)session.updates);
                if (session.steps)
                    fprintf(stderr, "metal.step steps=%llu commands=%llu\n",
                            (unsigned long long)session.steps, (unsigned long long)session.commands);
                [sessions removeObjectAtIndex:i];
                return;
            }
            abort();
        }
    }
}

static MTSessionArena *owner(const float *x) {
    for (MTSessionArena *session in sessions) {
        id<MTLBuffer> buffer = session.buffer;
        if ((uintptr_t)x - (uintptr_t)buffer.contents < buffer.length) return session;
    }
    return nil;
}

static void encodeProduct(MTSessionArena *session, id<MTLCommandBuffer> command,
                          float *out, const float *a, const float *b, int64_t rank, int64_t k,
                          const int64_t *dims, const int64_t *sa, const int64_t *sb) {
    const float *base = session.buffer.contents;
    BOOL tiled = [runtime encodeMatmul:command arena:session.buffer left:(a-base) right:(b-base)
                   output:(out-base) rank:rank inner:k dimensions:dims
              leftStrides:sa rightStrides:sb];
    if (tiled) ++session.tiledProducts;
    if (rank == 2) ++session.products;
    else ++session.batchedProducts;
}

// The planner splits at CPU operations and any literals outside the arena.
// Separate encoders on the tracked arena preserve dependencies and slot reuse.
void mt_training_matmul_group(float *const *table, const int64_t *code, int64_t count) {
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            MTSessionArena *session = owner(table[code[1]]);
            id<MTLCommandBuffer> command = [runtime commandBuffer];
            for (int64_t i = 0; i < count; ++i) {
                float *out = table[code[1]], *a = table[code[2]], *b = table[code[3]];
                if (!session || owner(out) != session || owner(a) != session || owner(b) != session) {
                    fprintf(stderr, "Metal matmul group requires one live shared arena\n");
                    abort();
                }
                int64_t rank = code[4];
                if (code[0] == 0) {
                    const int64_t *dims = code+6;
                    encodeProduct(session,command,out,a,b,rank,code[5],dims,dims+rank,dims+2*rank);
                } else {
                    const float *base = session.buffer.contents;
                    NSUInteger offsets[] = {out-base,a-base,b-base,0,0};
                    int fused = mt_training_fused(code[0]);
                    if (fused) {
                        const int64_t *right = code+6+3*rank;
                        const float *x = table[right[2]], *y = table[right[3]];
                        if (owner(x) != session || owner(y) != session) {
                            fprintf(stderr, "Metal fused operands outside session arena\n");
                            abort();
                        }
                        offsets[3] = x-base;
                        offsets[4] = y-base;
                    }
                    [runtime encodeTrainingOp:command arena:session.buffer code:code offsets:offsets];
                    if (fused) {
                        ++session.fused;
                        code += 6+3*rank;
                    } else if (code[0] == MTTrainCopy) ++session.copies;
                    else if (code[0] == MTTrainSum) ++session.reductions;
                    else ++session.elementwise;
                }
                code += 6+3*rank;
            }
            // No outstanding reads or writes may escape this synchronous call.
            [runtime finish:command];
            ++session.productCommands;
            ++session.productGroups;
        }
    }
}

// Validation has its own CPU workspace. In adaptive mode the planner
// sends all GPU products through mt_training_matmul_group. Individual
// calls here belong to rejected groups or isolated host products.
int mt_lm_try_matmul(float *out, const float *a, const float *b, int64_t rank, int64_t k,
                     const int64_t *dims, const int64_t *sa, const int64_t *sb) {
    const char *mode = getenv("MT_TRAIN_MATMUL");
    if (!mode || strcmp(mode, "1")) return 0;
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            MTSessionArena *session = owner(out);
            if (!session) return 0;
            if (session.adaptiveGroups || rank > MTMatMaxRank || owner(a) != session || owner(b) != session) {
                ++session.hostProducts;
                return 0;
            }
            id<MTLCommandBuffer> command = [runtime commandBuffer];
            encodeProduct(session,command,out,a,b,rank,k,dims,sa,sb);
            [runtime finish:command];
            ++session.productCommands;
            return 1;
        }
    }
}

static void dispatch(float *out, const float *x, const float *rhs, int forward,
                     const MTTrainingMLP *mlp, const MTTrainingBackward *backward) {
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            prepareRuntime();
            MTSessionArena *session = owner(x);
            if ((mlp || backward) && !session) {
                fprintf(stderr, "Metal MLP requires a live shared arena\n");
                abort();
            }
            uint64_t before = runtime.completedCommands;
            MTTrainTensor right = forward ? MTTrainW : MTTrainDY;
            MTTrainTensor result = forward ? MTTrainY : MTTrainDW;
            DispatchTimes *times = &timesByPass[forward];
            int measure = profile && ++times->calls > 20;
            int64_t start = measure ? mt455_now_ns() : 0;
            if (!session) {
                memcpy([runtime contents:MTTrainX], x, [runtime lengthInBytes:MTTrainX]);
                memcpy([runtime contents:right], rhs, [runtime lengthInBytes:right]);
            }
            int64_t copied = measure ? mt455_now_ns() : 0;
            id<MTLCommandBuffer> command = [runtime commandBuffer];
            if (backward) {
                [runtime encodeBackward:command arena:session.buffer tensors:backward];
                gradientPass = "backward";
                session.backwards++;
            } else if (mlp && !hostSiLU && !splitForward) {
                [runtime encodeMLP:command arena:session.buffer tensors:mlp];
            } else if (session) {
                [runtime encodePass:command forward:forward arena:session.buffer input:x right:rhs result:out];
            } else if (forward) [runtime encodeForward:command];
            else [runtime encodeDW:command];
            int64_t encoded = measure ? mt455_now_ns() : 0;
            [runtime finish:command];
            int64_t completed = measure ? mt455_now_ns() : 0;
            int64_t outputStart = completed;
            // Diagnostic hybrid runs isolate the three GPU intervals on
            // real batches. Keep normal and single-command runs intact.
            if (mlp && splitForward) {
                if (measure) projectionGPU += command.GPUEndTime - command.GPUStartTime;
                for (int stage = 0; stage < 2; ++stage) {
                    int64_t begin = measure ? mt455_now_ns() : 0;
                    id<MTLCommandBuffer> part = [runtime commandBuffer];
                    if (stage == 0)
                        [runtime encodeSiLU:part arena:session.buffer tensors:mlp
                                      count:mt_training_batch()*mt_training_width()];
                    else
                        [runtime encodeLogits:part arena:session.buffer tensors:mlp];
                    int64_t ready = measure ? mt455_now_ns() : 0;
                    [runtime finish:part];
                    if (measure) {
                        outputStart = mt455_now_ns();
                        double gpu = part.GPUEndTime - part.GPUStartTime;
                        if (stage == 0) siluGPU += gpu;
                        else logitsGPU += gpu;
                        times->encode += ready - begin;
                        times->wait += outputStart - ready;
                        times->gpu += gpu;
                    }
                }
            }
            if (mlp && hostSiLU) {
                [runtime applyHostSiLU:session.buffer tensors:mlp];
                int64_t activated = measure ? mt455_now_ns() : 0;
                id<MTLCommandBuffer> logits = [runtime commandBuffer];
                [runtime encodeLogits:logits arena:session.buffer tensors:mlp];
                int64_t ready = measure ? mt455_now_ns() : 0;
                [runtime finish:logits];
                if (measure) {
                    int64_t end = mt455_now_ns();
                    times->hostSiLU += activated - completed;
                    times->encode += ready - activated;
                    times->wait += end - ready;
                    times->gpu += logits.GPUEndTime - logits.GPUStartTime;
                    outputStart = end;
                }
            }
            if (session) {
                session.commands += runtime.completedCommands-before;
                if (mlp) session.fullForwards++;
                if (forward) session.forwards++;
                else session.gradients++;
            } else memcpy(out, [runtime contents:result], [runtime lengthInBytes:result]);
            if (measure) {
                times->input += copied - start;
                times->encode += encoded - copied;
                times->wait += completed - encoded;
                times->output += mt455_now_ns() - outputStart;
                times->gpu += command.GPUEndTime - command.GPUStartTime;
            }
            static int reported[2];
            if (!reported[forward]) {
                fprintf(stderr, "metal.%s=completed tile=%d device=%s\n",
                        forward ? "forward" : gradientPass, forward ? runtime.forwardTile : runtime.backwardTile,
                        command.device.name.UTF8String);
                reported[forward] = 1;
            }
        }
    }
}

void mt_metal_mnist_dw(float *out, const float *x, const float *dy) {
    dispatch(out, x, dy, 0, NULL, NULL);
}

void mt_metal_mnist_forward(float *out, const float *x, const float *weights) {
    dispatch(out, x, weights, 1, NULL, NULL);
}

void mt_training_mlp(const float *x, const float *w1, const float *b1,
                     const float *w2, const float *b2, float *h, float *m,
                     float *e, float *d, float *y) {
    MTTrainingMLP mlp = {x,w1,b1,w2,b2,h,m,e,d,y};
    dispatch(h, x, w1, 1, &mlp, NULL);
}

void mt_training_backward(const float *x, const float *w2, const float *target,
                          const float *e, const float *den, float *h, float *y,
                          float *rows, float *loss, float *dw1, float *db1, float *dw2, float *db2) {
    MTTrainingBackward t = {x,w2,target,e,den,h,y,rows,loss,dw1,db1,dw2,db2};
    dispatch(dw1, x, h, 0, NULL, &t);
}

static int64_t update(float *const *p, MTAdamOptions options, BOOL single) {
    @autoreleasepool {
        @synchronized ([MTTrainingRuntime class]) {
            MTSessionArena *session = owner(p[0]);
            if (!session) abort();
            if (!session.invalid) session.invalid = [runtime newArenaWithLength:sizeof(uint32_t)];
            uint64_t before = runtime.completedCommands;
            DispatchTimes *times = &timesByPass[single ? 3 : 2];
            int measure = profile && ++times->calls > 20;
            int64_t start = measure ? mt455_now_ns() : 0;
            id<MTLCommandBuffer> command = [runtime commandBuffer];
            if (single) {
                // Separate encoders share one tracked arena. No host reads or
                // intermediate waits between the forward, AD and Adam passes.
                MTTrainingMLP mlp = {p[33],p[0],p[1],p[2],p[3],p[35],p[36],p[37],p[38],p[39]};
                MTTrainingBackward grad = {p[33],p[2],p[34],p[37],p[38],p[35],p[39],p[36],
                                           p[28],p[29],p[30],p[31],p[32]};
                [runtime encodeMLP:command arena:session.buffer tensors:&mlp];
                [runtime encodeBackward:command arena:session.buffer tensors:&grad];
            }
            [runtime encodeOptimizer:command arena:session.buffer tensors:p options:options invalid:session.invalid];
            int64_t encoded = measure ? mt455_now_ns() : 0;
            [runtime finish:command];
            session.commands += runtime.completedCommands-before;
            if (single) {
                session.steps++;
                session.forwards++;
                session.gradients++;
                session.fullForwards++;
                session.backwards++;
            }
            session.updates++;
            if (measure) {
                times->encode += encoded-start;
                times->wait += mt455_now_ns()-encoded;
                times->gpu += command.GPUEndTime-command.GPUStartTime;
            }
            return *(uint32_t *)session.invalid.contents == 0;
        }
    }
}

int64_t mt_training_optimizer(float *const *p, float lr, float b1, float b2, float eps, float wd) {
    return update(p,(MTAdamOptions){lr,b1,b2,eps,wd},NO);
}

int64_t mt_training_step(float *const *p, float lr, float b1, float b2, float eps, float wd) {
    return update(p,(MTAdamOptions){lr,b1,b2,eps,wd},YES);
}
