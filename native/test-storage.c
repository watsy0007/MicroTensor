#include "metal_training.h"
#include "test-training-matmul.h"
#include "test-training-ops.h"
#include "training_silu_index.h"
#include <assert.h>
#include <math.h>
#include <string.h>

// Compare every output bit across vector boundaries and gradient layouts.
static void check_adam(int rows, int cols, int rs, int cs, float wd) {
    int n = rows * cols;
    float w[99], m[99], v[99], grad[128];
    float ref[3][99], actual[3][99];
    float b1 = 0.9f, b2 = 0.999f, u1 = 1-b1, u2 = 1-b2;
    float a = 0.19f, b = 0.001999f, rate = 0.002f, eps = 1e-8f, one = 1;
    for (int i = 0; i < 128; ++i) grad[i] = (i%19-9) / 13.0f;
    for (int i = 0; i < n; ++i) {
        w[i] = (i-12) / 17.0f;
        m[i] = (i-3) / 21.0f;
        v[i] = i / 53.0f;
    }
    mt_moment(ref[1],n,&b1,m,&u1,grad,cols,rs,cs,0);
    mt_moment(ref[2],n,&b2,v,&u2,grad,cols,rs,cs,1);
    mt_adaptive(ref[0],n,w,&rate,ref[1],&a,ref[2],&b,&eps,&one,wd ? &wd : NULL);
    mt_adam_step(actual[0],actual[1],actual[2],w,m,v,grad,&a,&b,n,cols,rs,cs,
                 b1,u1,b2,u2,rate,eps,wd);
    for (int i = 0; i < 3; ++i)
        assert(memcmp(ref[i],actual[i],n*sizeof(float)) == 0);
}

static void check_finite(void) {
    const uint32_t good[] = {0, 0x80000000, 1, 0x807fffff, 0x7f7fffff, 0xff7fffff};
    const uint32_t bad[] = {0x7f800000, 0xff800000, 0x7fc00000, 0xff800001};
    float buf[67], *xs = buf + 1;
    for (int n = 0; n <= 65; ++n) {
        for (int i = 0; i < n; ++i) memcpy(xs+i, &good[i%6], sizeof(float));
        memcpy(xs+n, bad, sizeof(float));
        assert(mt_all_finite(xs, n));
        for (int i = 0; i < n; ++i) {
            for (int j = 0; j < 4; ++j) {
                memcpy(xs+i, &bad[j], sizeof(float));
                assert(!mt_all_finite(xs, n));
            }
            memcpy(xs+i, &good[i%6], sizeof(float));
        }
    }
}

static void check_silu_index(void) {
    static uint32_t table[MT_SILU_HEADER + 3];
    uint32_t *entries = table + MT_SILU_HEADER;
    assert(!mt_silu_pack(table, MT_SILU_FIRST-1, 0, 0, entries));
    assert(!mt_silu_pack(table, MT_SILU_END, 0, 0, entries));
    assert(!mt_silu_pack(table, MT_SILU_FIRST, -1025, 0, entries));
    assert(!mt_silu_pack(table, MT_SILU_FIRST, 0, 1024, entries));
    assert(mt_silu_pack(table, MT_SILU_FIRST, -1024, 1023, entries));
    assert(mt_silu_pack(table, MT_SILU_FIRST+1023, 1023, -1024, entries+1));
    assert(mt_silu_pack(table, (MT_SILU_END-1) | 0x80000000u, -1, 1, entries+2));
    mt_silu_index_finish(table);
    assert(entries[0] == 2047 && entries[1] == 0xfffff800u);
    assert((entries[2] >> 22) == 1023 && ((entries[2] >> 11) & 2047) == 1023);
    assert((entries[2] & 2047) == 1025);
    assert(table[2] == MT_SILU_HEADER + 2 && table[MT_SILU_BUCKETS] == table[2]);
    assert(mt_silu_index_valid(table, MT_SILU_HEADER + 3));
    assert(!mt_silu_index_valid(table, MT_SILU_HEADER + 2));
    table[3] = table[2] - 1;
    assert(!mt_silu_index_valid(table, MT_SILU_HEADER + 3));
}

// Tied logits, one-hot class 0, a single active input feature. The hidden
// preactivation is zero, so SiLU has value 0 and derivative 1/2.
static void check_training_backward(void) {
    static float x[100*784], w[10*128], target[1000], e[12800], den[12800];
    static float h[12800], y[1000], rows[100], dw1[784*128], db1[128], dw2[1280], db2[10];
    float loss;
    for (int i = 0; i < 12800; ++i) { e[i] = 1; den[i] = 2; }
    for (int r = 0; r < 100; ++r) { x[r*784+3] = 2; target[r*10] = 1; }
    w[7] = 1;
    mt_training_backward(x,w,target,e,den,h,y,rows,&loss,dw1,db1,dw2,db2);
    assert(fabsf(loss-logf(10)) < 5e-6f);
    assert(fabsf(db2[0]+0.9f) < 2e-6f && fabsf(db2[1]-0.1f) < 2e-6f);
    assert(fabsf(db1[7]+0.45f) < 1e-6f);
    assert(fabsf(dw1[3*128+7]+0.9f) < 2e-6f && dw1[3*128+8] == 0);
    for (int i = 0; i < 1280; ++i) assert(dw2[i] == 0);
}

static void check_training_optimizer(void) {
    static float banks[2][3*101770+2], grad[101770];
    const int sizes[] = {128*784,128,10*128,10,1,1,128*784,128,10*128,10,128*784,128,10*128,10};
    float loss = 1, *p[33];
    int offset = 0;
    for (int i=0; i<14; ++i) {
        p[i] = banks[0]+offset;
        p[i+14] = banks[1]+offset;
        if (i < 4) p[29+i] = grad+offset;
        offset += sizes[i];
    }
    p[28] = &loss;
    p[0][7*784+3] = 1;
    p[29][3*128+7] = 2;
    assert(mt_training_optimizer(p,0.125f,0.5f,0.75f,0.5f,0.25f));
    assert(*p[18] == 0.5f && *p[19] == 0.25f);
    assert(p[20][7*784+3] == 1 && p[24][7*784+3] == 1);
    assert(p[14][7*784+3] == (1-0.125f*0.25f)-0.125f*(2/2.5f));
    p[32][9] = 1e30f;
    assert(!mt_training_optimizer(p,0.125f,0.5f,0.75f,0.5f,0));
    p[32][9] = 0;
    loss = NAN;
    assert(!mt_training_optimizer(p,0.125f,0.5f,0.75f,0.5f,0));
    loss = 1;
    assert(mt_training_optimizer(p,0.125f,0.5f,0.75f,0.5f,0));
    assert(p[0][7*784+3] == 1 && *p[4] == 0 && *p[5] == 0);
}

static void check_forward_tiles(void) {
    const int batches[] = {50, 100, 200}, widths[] = {128, 256, 512};
    const int expected[3][3] = {{1, 2, 2}, {1, 2, 2}, {2, 2, 2}};
    for (int i = 0; i < 3; ++i) {
        for (int j = 0; j < 3; ++j) {
            int b = batches[i], h = widths[j];
            assert(mt_mnist_forward_tile(b, h, NULL) == expected[i][j]);
            assert(mt_mnist_forward_tile(b, h, "auto") == expected[i][j]);
            assert(mt_mnist_forward_tile(b, h, "1") == 1);
            assert(mt_mnist_forward_tile(b, h, "2") == 2);
            assert(mt_mnist_forward_tile(b, h, "4") == 4);
        }
    }
    assert(mt_mnist_forward_tile(100, 1024, NULL) == 1);
    assert(mt_mnist_forward_tile(51, 512, NULL) == 1);
    assert(mt_mnist_forward_tile(200, 512, "invalid") == 1);
}

static void check_training_matmul(void) {
    MTTrainingMatmul d;
    int64_t dims[] = {2,3}, sa[] = {4,1}, sb[] = {3,1};
    assert(mt_training_matmul_plan(&d,26,0,8,20,2,4,dims,sa,sb));
    assert(!mt_training_matmul_plan(&d,25,0,8,20,2,4,dims,sa,sb));
    assert(!mt_training_matmul_plan(&d,26,0,8,19,2,4,dims,sa,sb));
    assert(!mt_training_matmul_plan(&d,26,0,8,20,1,4,dims,sa,sb));
    assert(!mt_training_matmul_plan(&d,26,0,8,20,9,4,dims,sa,sb));
    assert(!mt_training_matmul_plan(&d,26,0,8,20,2,0,dims,sa,sb));
    sa[0] = -1;
    assert(!mt_training_matmul_plan(&d,26,0,8,20,2,4,dims,sa,sb));
    sa[0] = UINT32_MAX;
    assert(!mt_training_matmul_plan(&d,26,0,8,20,2,4,dims,sa,sb));

    static float arena[MatCapacity], ref[MatCapacity];
    uint32_t seed = 31;
    for (unsigned i = 0; i < sizeof(matCases)/sizeof(matCases[0]); ++i) {
        const MatCase *c = &matCases[i];
        assert(mt_training_matmul_plan(&d,MatCapacity,MatA,MatB,MatOut,
                                       c->rank,c->k,c->dims,c->sa,c->sb));
        for (int j = 0; j < MatCapacity; ++j) {
            seed = seed*1664525u + 1013904223u;
            arena[j] = ((int)(seed >> 8) - 8388608) * 0x1p-24f;
        }
        memcpy(ref,arena,sizeof(ref));
        matReference(ref,c);
        for (uint32_t z = 0; z < d.batches; ++z)
            for (uint32_t y = 0; y < d.dims[d.rank-2]; ++y)
                for (uint32_t x = 0; x < d.dims[d.rank-1]; ++x)
                    mt_training_matmul_element(arena,&d,x,y,z);
        assert(memcmp(ref,arena,sizeof(ref)) == 0);
        assert(mt_training_can_tile2(&d) == matExpectsTile2(c));
        if (mt_training_can_tile2(&d)) {
            memset(arena+MatOut,0,d.dims[0]*d.dims[1]*sizeof(float));
            for (uint32_t y = 0; y < d.dims[0]/2; ++y)
                for (uint32_t x = 0; x < d.dims[1]/2; ++x)
                    mt_training_matmul_tile2(arena,&d,x,y);
            assert(memcmp(ref,arena,sizeof(ref)) == 0);
        }
    }
}

static void check_training_ops(void) {
    float actual[OpCapacity], ref[OpCapacity];
    for (int i = 0; i < OpCapacity; ++i) actual[i] = (i-17)/23.0f;
    memcpy(ref,actual,sizeof(ref));
    opReference(ref);
    MTTrainingOp d;
    for (size_t i = 0; i < sizeof(opCases)/sizeof(opCases[0]); ++i) {
        const int64_t *c = opCases[i];
        assert(mt_training_op_plan(&d,c,OpCapacity,c[1],c[2],c[3]));
        MTTrainingOp right;
        int fused = mt_training_fused(c[0]);
        if (fused) {
            assert(mt_training_right_product(c));
            int64_t mismatch[sizeof(opCases[0])/sizeof(*c)];
            memcpy(mismatch,c,sizeof(mismatch));
            mismatch[6] += 1;
            assert(!mt_training_right_product(mismatch));
            const int64_t *r = c+6+3*c[4];
            assert(!mt_training_op_plan(&right,r,OpCapacity,c[1],c[1],r[3]));
            assert(mt_training_op_plan(&right,r,OpCapacity,c[1],r[2],r[3]));
        }
        for (uint32_t j = 0; j < d.count; ++j) {
            float v = mt_training_op_value(actual+d.a,actual+d.b,&d,j);
            if (fused) v += mt_training_op_value(actual+right.a,actual+right.b,&right,j);
            actual[d.out+j] = v;
        }
    }
    assert(memcmp(actual,ref,sizeof(ref)) == 0);
    assert(!mt_training_op_plan(&d,opCases[0],OpCapacity,OpX+1,OpX,OpX));
    assert(!mt_training_op_plan(&d,opCases[4],OpSum+4,OpSum,OpMul,OpMul));
    int64_t bad[] = {MTTrainSum,0,0,0,1,1, 3,1,1};
    assert(!mt_training_op_shape(&d,bad));
    bad[5] = 0; bad[7] = UINT32_MAX;
    assert(!mt_training_op_shape(&d,bad));
}

int main(void) {
 check_training_ops();
 check_training_matmul();
 check_forward_tiles();
 check_finite();
 check_training_backward();
 check_training_optimizer();
 check_silu_index();
 for (int cols = 1; cols <= 9; ++cols) {
     check_adam(3,cols,cols,1,0);
     check_adam(3,cols,1,3,0.01f);
     check_adam(3,cols,0,0,0);
     for (int rows = 4; rows <= 11; ++rows) {
         check_adam(rows,cols,1,rows,0);
         check_adam(rows,cols,1,rows+2,0.01f);
     }
 }
 float a[]={1,2,3,4,5}, w[]={1,2,3,4,5,5,4,3,2,1}, out[5], stack[3];
 mt_matmul13(out,a,w,1,5,2,5,1,1,5); assert(out[0]==55 && out[1]==35);
 const float *slots[]={a,w}; int64_t dims[]={5}, code[]={0,0,1,0,1,1,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,code,3,stack); assert(out[0]==2 && out[4]==10);
 int64_t fast[]={9,0,0,10,1,0,5,0,0};
 mt_fuse_slots(out,slots,5,1,dims,fast,3,stack); assert(out[0]==2 && out[4]==6);
 return 0;
}
