#ifndef MT_TEST_TRAINING_MATMUL_H
#define MT_TEST_TRAINING_MATMUL_H
#include "training_matmul.h"
#include "storage.h"
#include <string.h>

// Independent, unaligned element offsets, with room around each tensor for
// guard values. Compare the entire arena after each dispatch.
enum { MatA = 3, MatB = 32779, MatOut = 65553, MatCapacity = 98336 };
typedef struct {
    const char *name;
    int64_t rank, k, dims[MTMatMaxRank], sa[MTMatMaxRank], sb[MTMatMaxRank];
} MatCase;

static const MatCase matCases[] = {
    // Y = X W^T, dX = dY W, dW = dY^T X.
    {"linear", 2,32, {32,64}, {32,1}, {1,32}},
    {"linear.dx", 2,64, {32,32}, {64,1}, {32,1}},
    {"linear.dw", 2,32, {64,32}, {1,64}, {32,1}},
    {"linear.wide", 2,64, {128,128}, {64,1}, {1,64}},
    {"scale.ffn", 2,128, {128,256}, {128,1}, {1,128}},
    {"scale.dx", 2,256, {128,128}, {256,1}, {128,1}},
    {"scale.dw", 2,128, {256,128}, {1,256}, {128,1}},
    {"scale.tail", 2,67, {66,70}, {69,1}, {1,71}},
    {"scale.odd", 2,64, {65,64}, {64,1}, {1,64}},
    {"padded.tail", 2,11, {5,7}, {13,1}, {1,15}},
    {"short", 2,3, {1,5}, {3,1}, {1,3}},
    {"sliced", 3,7, {3,5,9}, {128,18,2}, {256,29,3}},
    {"permuted.heads", 4,8, {2,4,16,16}, {512,8,32,1}, {512,8,1,32}},
    // [batch, KV heads, groups, time, depth]. Shared K/V have stride zero
    // on the group axis. dK and dV here precede the group reduction.
    {"gqa.qk", 5,8, {2,2,2,64,64}, {2048,1024,512,8,1}, {1024,512,0,1,8}},
    {"gqa.dq", 5,64, {2,2,2,64,8}, {16384,8192,4096,64,1}, {1024,512,0,8,1}},
    {"gqa.dk", 5,64, {2,2,2,64,8}, {16384,8192,4096,1,64}, {2048,1024,512,8,1}},
    {"gqa.pv", 5,64, {2,2,2,64,8}, {16384,8192,4096,64,1}, {1024,512,0,8,1}},
    {"gqa.dp", 5,8, {2,2,2,64,64}, {2048,1024,512,8,1}, {1024,512,0,1,8}},
    {"gqa.dv", 5,64, {2,2,2,64,8}, {16384,8192,4096,1,64}, {2048,1024,512,8,1}},
};

static int matExpectsTile2(const MatCase *c) {
    return !strcmp(c->name,"linear.wide") || !strcmp(c->name,"scale.ffn") ||
           !strcmp(c->name,"scale.dx") || !strcmp(c->name,"scale.dw") || !strcmp(c->name,"scale.tail");
}

static void matReference(float *arena, const MatCase *c) {
    int64_t batches = 1;
    for (int i = 0; i < c->rank-2; ++i) batches *= c->dims[i];
    mt_batch_matmul(arena+MatOut, arena+MatA, arena+MatB, batches,
                    c->rank,c->k,c->dims,c->sa,c->sb);
}
#endif
