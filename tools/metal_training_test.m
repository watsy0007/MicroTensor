#import "metal_training.h"
#include "session.h"
#include "storage.h"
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
    printf("Metal training forward=%d dw=%d bitwise PASS\n", ft, bt);
}

int main(void) {
    @autoreleasepool {
        run(1, 4);
        run(2, 1);
    }
    return 0;
}
