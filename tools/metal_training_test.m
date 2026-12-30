#import "metal_training.h"
#include "session.h"
#include "test-training-matmul.h"
#include "test-training-ops.h"
#include <time.h>
#include "training_silu_index.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void fill(float *data, size_t n, uint32_t seed) {
    for (size_t i = 0; i < n; ++i) {
        seed = seed * 1664525u + 1013904223u;
        data[i] = ((int)(seed >> 8) - 8388608) * 0x1p-24f;
    }
}

static void check(const char *name, const float *gpu, const float *cpu, size_t n) {
    for (size_t i = 0; i < n; ++i) {
        if (memcmp(gpu+i, cpu+i, sizeof(float))) {
            fprintf(stderr, "%s[%zu] GPU=%a CPU=%a\n", name, i, gpu[i], cpu[i]);
            exit(EXIT_FAILURE);
        }
    }
}

// Report drift by tensor before applying the separate byte-exact checkpoint gate.
static void compareTensor(const char *name, const float *gpu, const float *cpu, size_t n) {
    size_t different = 0, worst = 0;
    float maxError = 0, scaled = 0;
    for (size_t i = 0; i < n; ++i) {
        if (!isfinite(gpu[i]) || !isfinite(cpu[i])) {
            fprintf(stderr, "%s[%zu] non-finite\n", name, i);
            exit(EXIT_FAILURE);
        }
        different += memcmp(gpu+i, cpu+i, sizeof(float)) != 0;
        float error = fabsf(gpu[i] - cpu[i]);
        if (error > maxError) { maxError = error; worst = i; }
        scaled = fmaxf(scaled, error / fmaxf(1, fabsf(cpu[i])));
    }
    printf("mlp.%s different=%zu/%zu max_abs=%.9g index=%zu scaled=%.9g\n",
           name, different, n, maxError, worst, scaled);
    if (scaled > 1e-5f) exit(EXIT_FAILURE);
}

static void checkMLP(MTTrainingRuntime *rt, BOOL calibrated) {
    // Mirror the planner's in-place projection and SiLU slots. Use a nonzero
    // offset for X to exercise bindings independent of the tensor order.
    enum { X = 64, W = X+78400, B = W+128*784, V = B+128, C = V+1280,
           H = C+64, M = H+12800, E = M+12800, D = E+12800, Y = D+12800 };
    __attribute__((objc_precise_lifetime)) id<MTLBuffer> arena = [rt newArenaWithLength:(Y+1000)*sizeof(float)];
    float *p = arena.contents;
    MTTrainingMLP t = {p+X,p+W,p+B,p+V,p+C,p+H,p+M,p+E,p+D,p+Y};
    static float h[12800], m[1000], e[12800], d[12800], y[1000];
    fill(p, H, 23);
    for (int i = W; i < B; ++i) p[i] *= 0.125f;
    for (int i = V; i < C; ++i) p[i] *= 0.25f;
    mt_training_mlp(t.x,t.w1,t.b1,t.w2,t.b2,h,m,e,d,y);
    id<MTLCommandBuffer> command = [rt commandBuffer];
    [rt encodeMLP:command arena:arena tensors:&t];
    [rt finish:command];
    compareTensor("exp", t.exponential, e, 12800);
    compareTensor("denominator", t.denominator, d, 12800);
    compareTensor("hidden", t.hidden, h, 12800);
    compareTensor("projection", t.projection, m, 1000);
    compareTensor("logits", t.logits, y, 1000);
    if (calibrated) {
        check("calibrated exp", t.exponential, e, 12800);
        check("calibrated denominator", t.denominator, d, 12800);
        check("calibrated hidden", t.hidden, h, 12800);
        check("calibrated projection", t.projection, m, 1000);
        check("calibrated logits", t.logits, y, 1000);
        printf("MLP calibrated Metal forward bitwise PASS\n");
        return;
    }
    // Isolate reduction order and bias from any upstream exp/div differences.
    mt_matmul13(m, t.hidden, t.w2, 100,128,10, 128,1,1,128);
    for (int i = 0; i < 1000; ++i) y[i] = m[i] + t.b2[i%10];
    check("second projection", t.projection, m, 1000);
    check("logits bias", t.logits, y, 1000);

    // Rebuild the reference overwritten by the isolated second-layer test.
    mt_matmul13(m, h, t.w2, 100,128,10, 128,1,1,128);
    for (int i = 0; i < 1000; ++i) y[i] = m[i] + t.b2[i%10];
    command = [rt commandBuffer];
    [rt encodePass:command forward:YES arena:arena input:t.x right:t.w1 result:t.hidden];
    [rt finish:command];
    [rt applyHostSiLU:arena tensors:&t];
    command = [rt commandBuffer];
    [rt encodeLogits:command arena:arena tensors:&t];
    [rt finish:command];
    check("strict exp", t.exponential, e, 12800);
    check("strict denominator", t.denominator, d, 12800);
    check("strict hidden", t.hidden, h, 12800);
    check("strict projection", t.projection, m, 1000);
    check("strict logits", t.logits, y, 1000);
    printf("MLP Metal projections + CPU SiLU bitwise PASS\n");
}

static void checkOptimizer(MTTrainingRuntime *rt) {
    const int sizes[] = {128*784,128,10*128,10,1,1,128*784,128,10*128,10,128*784,128,10*128,10};
    NSUInteger offsets[33], total = 0;
    for (int i=0; i<33; ++i) {
        offsets[i] = total;
        total += (sizes[i<28 ? i%14 : i==28 ? 4 : i-29]+63)&~63;
    }
    __attribute__((objc_precise_lifetime)) id<MTLBuffer> arena = [rt newArenaWithLength:total*sizeof(float)];
    id<MTLBuffer> invalid = [rt newArenaWithLength:sizeof(uint32_t)];
    float *cpu = calloc(total,sizeof(float)), *p[33], *ref[33];
    if (!cpu) exit(EXIT_FAILURE);
    for (int i=0; i<33; ++i) {
        p[i] = (float *)arena.contents+offsets[i];
        ref[i] = cpu+offsets[i];
    }
    fill(cpu,total,53);
    *ref[4] = *ref[5] = 0;
    for (int i=10; i<14; ++i)
        for (int j=0; j<sizes[i]; ++j) ref[i][j] = fabsf(ref[i][j]);
    // Zero gradients let m decay across the normal/subnormal boundary.
    // The product 5000003 * 0.9f also exposes double rounding at half a unit.
    const uint32_t tiny[] = {1u,0x80000001u,5000003u,0x807fffffu,0x00800000u,0x80800001u};
    memcpy(ref[6],tiny,sizeof(tiny));
    for (size_t j=0; j<sizeof(tiny)/sizeof(*tiny); ++j) {
        ref[29][j*128] = 0;
        ref[10][j] = 0;
        if (j >= 2) ref[0][j] = 0; // also expose the bias-corrected direction
    }
    for (int trial=0; trial<6; ++trial) {
        MTAdamOptions opt = {0.002f,0.9f,0.999f,1e-8f,trial ? 0.01f : 0};
        memcpy(arena.contents,cpu,total*sizeof(float));
        if (trial == 2) *p[28] = NAN;
        if (trial == 3) p[32][9] = 1e30f; // finite gradient overflows v
        if (trial == 4) *p[4] = INFINITY;
        if (trial == 4) *ref[4] = INFINITY;
        id<MTLCommandBuffer> command = [rt commandBuffer];
        [rt encodeOptimizer:command arena:arena tensors:p options:opt invalid:invalid];
        [rt finish:command];
        BOOL rejected = *(uint32_t *)invalid.contents != 0;
        if (rejected != (trial >= 2 && trial <= 4)) {
            fprintf(stderr,"invalid optimizer status on trial %d\n",trial);
            exit(EXIT_FAILURE);
        }
        check("source bank",p[0],cpu,offsets[14]);
        if (trial == 4) *ref[4] = 0;
        if (rejected) continue;
        if (!mt_training_optimizer(ref,opt.lr,opt.b1,opt.b2,opt.eps,opt.wd)) exit(EXIT_FAILURE);
        for (int i=0; i<14; ++i) check("Adam state",p[i+14],ref[i+14],sizes[i]);
    }
    free(cpu);
    printf("Metal Adam/AdamW state, rejection and recovery bitwise PASS\n");
}

static int compareTimes(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

// Loss = sum(Y*Y)/2 gives dY = Y. Both gradients consume the forward
// result without an intervening host wait or a copy out of the arena.
static void checkMatmulChain(MTTrainingRuntime *rt) {
    enum { X = 3, W = X+32*32, Y = W+64*32, DX = Y+32*64, DW = DX+32*32, End = DW+64*32+1 };
    static float ref[End];
    id<MTLBuffer> arena = [rt newArenaWithLength:sizeof(ref)];
    fill(ref, End, 79);
    memcpy(arena.contents, ref, sizeof(ref));
    const int offsets[][3] = {{X,W,Y}, {Y,W,DX}, {Y,X,DW}};
    id<MTLCommandBuffer> cmd = [rt commandBuffer];
    for (int i = 0; i < 3; ++i) {
        const MatCase *c = &matCases[i];
        int a = offsets[i][0], b = offsets[i][1], out = offsets[i][2];
        mt_batch_matmul(ref+out,ref+a,ref+b,1,2,c->k,c->dims,c->sa,c->sb);
        [rt encodeMatmul:cmd arena:arena left:a right:b output:out
                    rank:c->rank inner:c->k dimensions:c->dims
             leftStrides:c->sa rightStrides:c->sb];
    }
    [rt finish:cmd];
    check("linear.chain", arena.contents, ref, End);
    printf("matmul.linear.chain forward dx dw BITWISE PASS\n");
}

static void checkTrainingOps(MTTrainingRuntime *rt) {
    float ref[OpCapacity];
    id<MTLBuffer> arena = [rt newArenaWithLength:sizeof(ref)];
    fill(ref,OpCapacity,137);
    memcpy(arena.contents,ref,sizeof(ref));
    opReference(ref);
    id<MTLCommandBuffer> command = [rt commandBuffer];
    for (size_t i = 0; i < sizeof(opCases)/sizeof(opCases[0]); ++i) {
        const int64_t *c = opCases[i];
        const int64_t *right = c+6+3*c[4];
        NSUInteger offsets[] = {c[1],c[2],c[3],right[2],right[3]};
        [rt encodeTrainingOp:command arena:arena code:c offsets:offsets];
    }
    [rt finish:command];
    check("training.ops",arena.contents,ref,OpCapacity);
    printf("Metal copy, broadcast arithmetic, ordered sum and fused products BITWISE PASS\n");
}

static void checkMatmul(MTTrainingRuntime *rt) {
    enum { Trials = 11 };
    static float ref[MatCapacity];
    id<MTLBuffer> arena = [rt newArenaWithLength:sizeof(ref)];
    for (size_t i = 0; i < sizeof(matCases)/sizeof(matCases[0]); ++i) {
        const MatCase *c = &matCases[i];
        BOOL expected = rt.useMatmulTiles && matExpectsTile2(c);
        double cpu[Trials], gpu[Trials], wall[Trials];
        for (int j = -1; j < Trials; ++j) {
            @autoreleasepool {
                fill(ref, MatCapacity, (uint32_t)(31+i*Trials+j));
                memcpy(arena.contents, ref, sizeof(ref));
                uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
                matReference(ref,c);
                uint64_t end = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
                id<MTLCommandBuffer> cmd = [rt commandBuffer];
                BOOL tiled = [rt encodeMatmul:cmd arena:arena left:MatA right:MatB output:MatOut
                            rank:c->rank inner:c->k dimensions:c->dims
                     leftStrides:c->sa rightStrides:c->sb];
                [rt finish:cmd];
                uint64_t done = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
                if (tiled != expected) {
                    fprintf(stderr, "Unexpected tile selection for %s\n", c->name);
                    abort();
                }
                check(c->name, arena.contents, ref, MatCapacity);
                if (j >= 0) {
                    cpu[j] = (end-start)/1e3;
                    wall[j] = (done-end)/1e3;
                    gpu[j] = (cmd.GPUEndTime-cmd.GPUStartTime)*1e6;
                }
            }
        }
        qsort(cpu, Trials, sizeof(double), compareTimes);
        qsort(wall, Trials, sizeof(double), compareTimes);
        qsort(gpu, Trials, sizeof(double), compareTimes);
        printf("matmul.%s%s cpu_us=%.3f gpu_us=%.3f wall_us=%.3f BITWISE PASS\n",
               expected ? "tile2." : (rt.useMatmulTiles ? "fallback." : ""),
               c->name, cpu[Trials/2], gpu[Trials/2], wall[Trials/2]);
    }
}

static void run(int ft, int bt) {
    MTTrainingRuntime *rt = [[MTTrainingRuntime alloc] initWithForwardTile:ft backwardTile:bt];
    static float y[100*128], dw[784*128];
    float *x = [rt contents:MTTrainX], *w = [rt contents:MTTrainW];
    float *dy = [rt contents:MTTrainDY];
    fill(w, 128*784, 1);
    for (int i = 0; i < 2; ++i) {
        fill(x, 100*784, 2+i);
        fill(dy, 100*128, 4+i);
        mt_matmul13(y, x, w, 100,784,128, 784,1,1,784);
        mt_matmul_strided(dw, x, dy, 784,100,128, 1,784,128,1);
        id<MTLCommandBuffer> command = [rt commandBuffer];
        [rt encodeForward:command];
        [rt encodeDW:command];
        [rt finish:command];
        check("forward", [rt contents:MTTrainY], y, 100*128);
        check("dw", [rt contents:MTTrainDW], dw, 784*128);
    }
    printf("Metal first layer forward=%d dw=%d bitwise PASS\n", ft, bt);
    checkMLP(rt, NO);
    if (ft == 1) {
        checkOptimizer(rt);
        checkMatmul(rt);
        rt.useMatmulTiles = YES;
        checkMatmul(rt);
        rt.useMatmulTiles = NO;
        checkMatmulChain(rt);
        checkTrainingOps(rt);
    }
}

static uint32_t bits(float f) {
    uint32_t u;
    memcpy(&u, &f, sizeof(u));
    return u;
}

// With ten classes, max shifting bounds the log argument to [1,10].
// Replay through the same Metal helper used by the training kernel.
static void calibrateLog(MTTrainingRuntime *rt, NSString *path) {
    enum { N = 1 << 20 };
    NSMutableData *table = [NSMutableData dataWithLength:MTLogTableBytes];
    uint8_t *bytes = table.mutableBytes;
    memset(bytes, 0x88, table.length);
    id<MTLBuffer> out = [rt newArenaWithLength:N*sizeof(float)];
    unsigned changed = 0;
    for (int pass = 0; pass < 2; ++pass) {
        [rt loadLogTable:table];
        for (uint32_t start = 0; start < MTLogCount; start += N) {
            uint32_t n = MIN(N, MTLogCount-start);
            [rt scanLog:out base:MTLogFirst+start count:n];
            const float *gpu = out.contents;
            for (uint32_t i = 0; i < n; ++i) {
                uint32_t index = start+i, key = MTLogFirst+index;
                float x;
                memcpy(&x, &key, sizeof(x));
                int64_t delta = (int64_t)bits(logf(x)) - bits(gpu[i]);
                if (!delta) continue;
                if (pass || delta < -8 || delta > 7) {
                    fprintf(stderr, "loss log pass=%d input=%a delta=%lld\n", pass, x, (long long)delta);
                    exit(EXIT_FAILURE);
                }
                unsigned shift = 4*(index%2);
                bytes[index/2] = (bytes[index/2] & ~(15u << shift)) | ((unsigned)(delta+8) << shift);
                ++changed;
            }
        }
    }
    printf("loss.log verified=%u corrections=%u bytes=%zu\n", (unsigned)MTLogCount, changed, (size_t)table.length);
    if (![table writeToFile:path atomically:YES]) exit(EXIT_FAILURE);
}

static void checkBackward(MTTrainingRuntime *rt) {
    enum { X = 0, V = X+78400, T = V+1280, E = T+1024, D = E+12800,
           H = D+12800, Y = H+12800, R = Y+1024, L = R+128,
           W1 = L+64, B1 = W1+784*128, W2 = B1+128, B2 = W2+1280 };
    __attribute__((objc_precise_lifetime)) id<MTLBuffer> arena =
        [rt newArenaWithLength:(B2+10)*sizeof(float)];
    float *p = arena.contents;
    MTTrainingBackward t = {p+X,p+V,p+T,p+E,p+D,p+H,p+Y,p+R,p+L,p+W1,p+B1,p+W2,p+B2};
    static float h[12800], y[1000], rows[100], loss, w1[784*128], b1[128], w2[1280], b2[10];
    fill(p, T, 37);
    fill(h, 12800, 41);
    fill(y, 1000, 43);
    for (int i = 0; i < 12800; ++i) {
        p[E+i] = expf(-h[i]);
        p[D+i] = 1.0f + p[E+i];
        h[i] /= p[D+i];
    }
    for (int i = 0; i < 1000; ++i) {
        int r = i/10, j = i%10;
        p[T+i] = r%2 ? 0.1f : (j == r%10);
        y[i] = r == 0 ? 0 : r == 1 ? (j == 0 ? 40 : -30) : y[i]*16;
    }
    memcpy(t.hidden, h, sizeof(h));
    memcpy(t.logits, y, sizeof(y));
    mt_training_backward(t.x,t.w2,t.target,t.e,t.den,h,y,rows,&loss,w1,b1,w2,b2);
    id<MTLCommandBuffer> command = [rt commandBuffer];
    [rt encodeBackward:command arena:arena tensors:&t];
    [rt finish:command];
    check("loss rows",t.rows,rows,100);
    check("loss",t.loss,&loss,1);
    check("dLogits",t.logits,y,1000);
    check("dW2",t.dw2,w2,1280);
    check("db2",t.db2,b2,10);
    check("dHidden",t.hidden,h,12800);
    check("dW1",t.dw1,w1,784*128);
    check("db1",t.db1,b1,128);
    printf("Metal loss and backward bitwise PASS\n");
}

// Exercise the actual Metal pipeline and the host math library on every
// FP32 argument with 2^-26 <= |z| < 80, independently of model data.
// The second pass checks the uploaded table, including the lookup itself.
static void calibrate(NSString *path, NSString *indexedPath, NSString *logPath) {
    enum { N = 1 << 20, First = MT_SILU_FIRST, End = MT_SILU_END };
    _Static_assert((End - First) % N == 0, "calibration requires whole batches");
    MTTrainingRuntime *rt = [[MTTrainingRuntime alloc] initWithForwardTile:1 backwardTile:4];
    __attribute__((objc_precise_lifetime)) id<MTLBuffer> arena =
        [rt newArenaWithLength:(128+3*N)*sizeof(float)];
    float *p = arena.contents;
    memset(p, 0, 128*sizeof(float));
    MTTrainingMLP t = {.b1=p, .hidden=p+128, .exponential=p+128+N, .denominator=p+128+2*N};
    NSMutableData *data = [NSMutableData dataWithLength:sizeof(uint32_t)];
    NSMutableData *packed = indexedPath ? [NSMutableData dataWithLength:MT_SILU_HEADER*sizeof(uint32_t)] : nil;
    uint32_t count = 0;
    for (int pass = 0; pass < (packed ? 3 : 2); ++pass) {
        NSMutableData *current = pass == 2 ? packed : data;
        BOOL indexed = [rt loadSiLUTable:current];
        if (indexed != (pass == 2)) exit(EXIT_FAILURE);
        for (uint32_t sign = 0; sign < 2; ++sign) {
            for (uint32_t start = First; start < End; start += N) {
                @autoreleasepool {
                    uint32_t base = (sign << 31) | start;
                    for (uint32_t i = 0; i < N; ++i) {
                        uint32_t key = base + i;
                        memcpy(t.hidden+i, &key, sizeof(key));
                    }
                    id<MTLCommandBuffer> cmd = [rt commandBuffer];
                    [rt encodeSiLU:cmd arena:arena tensors:&t count:N];
                    [rt finish:cmd];
                    for (uint32_t i = 0; i < N; ++i) {
                        uint32_t key = base + i;
                        float z;
                        memcpy(&z, &key, sizeof(z));
                        float e = expf(-z), d = 1.0f + e, h = z / d;
                        if (bits(t.exponential[i]) == bits(e) && bits(t.denominator[i]) == bits(d)
                            && bits(t.hidden[i]) == bits(h)) continue;
                        if (pass || count >= MT_SILU_LIMIT) {
                            fprintf(stderr, "SiLU %s at z=%a exceptions=%u\n",
                                    pass ? "replay mismatch" : "table too large", z, count);
                            exit(EXIT_FAILURE);
                        }
                        uint32_t entry[] = {key, bits(e), bits(h)};
                        [data appendBytes:entry length:sizeof(entry)];
                        if (packed) {
                            uint32_t word;
                            int64_t de = (int64_t)bits(e) - bits(t.exponential[i]);
                            int64_t dh = (int64_t)bits(h) - bits(t.hidden[i]);
                            if (!mt_silu_pack(packed.mutableBytes, key, de, dh, &word)) {
                                fprintf(stderr, "SiLU correction too large at z=%a\n", z);
                                exit(EXIT_FAILURE);
                            }
                            [packed appendBytes:&word length:sizeof(word)];
                        }
                        ++count;
                    }
                }
            }
        }
        if (!pass) {
            memcpy(data.mutableBytes, &count, sizeof(count));
            if (packed) mt_silu_index_finish(packed.mutableBytes);
        } else {
            checkMLP(rt, YES);
        }
        printf("silu.%s inputs=%u exceptions=%u bytes=%zu\n",
               indexed ? "indexed_verified" : pass ? "verified" : "scan",
               2u*(End-First), count, (size_t)current.length);
        fflush(stdout);
    }
    if (logPath) {
        calibrateLog(rt, logPath);
        checkBackward(rt);
    }
    if (![data writeToFile:path atomically:YES]) exit(EXIT_FAILURE);
    if (packed && ![packed writeToFile:indexedPath atomically:YES]) exit(EXIT_FAILURE);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if ((argc >= 3 && argc <= 5) && !strcmp(argv[1], "--calibrate")) {
            calibrate([NSString stringWithUTF8String:argv[2]],
                      argc >= 4 ? [NSString stringWithUTF8String:argv[3]] : nil,
                      argc == 5 ? [NSString stringWithUTF8String:argv[4]] : nil);
            return 0;
        }
        if (argc != 1) return EXIT_FAILURE;
        run(1, 4);
        run(2, 1);
        run(4, 4);
    }
    return 0;
}
