#ifndef MT_TEST_TRAINING_OPS_H
#define MT_TEST_TRAINING_OPS_H
#include "training_ops.h"

// Transpose a padded 5x3 input, broadcast a row and a scalar, multiply,
// sum down rows and evaluate both fused expressions. Table IDs are
// element offsets. Each case has space for a second product record.
enum { OpX=3, OpBias=27, OpScalar=34, OpCopy=37, OpAdd=53, OpSub=69,
       OpMul=85, OpSum=101, OpPair=109, OpGrad=125, OpCapacity=143 };
static const int64_t opCases[][24] = {
    {MTTrainCopy,OpCopy,OpX,OpX,2,0, 3,5, 1,4, 1,4},
    {MTTrainAdd,OpAdd,OpCopy,OpBias,2,0, 3,5, 5,1, 0,1},
    {MTTrainSub,OpSub,OpAdd,OpScalar,2,0, 3,5, 5,1, 0,0},
    {MTTrainMul,OpMul,OpSub,OpCopy,2,0, 3,5, 5,1, 5,1},
    {MTTrainSum,OpSum,OpMul,OpMul,2,0, 3,5, 5,1, 5,1},
    {MTTrainSumProducts,OpPair,OpMul,OpScalar,2,0, 3,5, 5,1, 0,0,
     MTTrainMul,OpPair,OpX,OpBias,2,0, 3,5, 1,4, 0,1},
    {MTTrainAddProduct,OpGrad,OpPair,OpPair,2,0, 3,5, 5,1, 5,1,
     MTTrainMul,OpGrad,OpCopy,OpSum,2,0, 3,5, 5,1, 0,1}
};

static void opReference(float *p) {
    for (int j = 0; j < 5; ++j) {
        float sum = 0;
        for (int i = 0; i < 3; ++i) {
            int k = 5*i+j;
            p[OpCopy+k] = p[OpX+4*j+i];
            p[OpAdd+k] = p[OpCopy+k]+p[OpBias+j];
            p[OpSub+k] = p[OpAdd+k]-p[OpScalar];
            p[OpMul+k] = p[OpSub+k]*p[OpCopy+k];
            sum += p[OpMul+k];
        }
        p[OpSum+j] = sum;
        for (int i = 0; i < 3; ++i) {
            int k = 5*i+j;
            p[OpPair+k] = p[OpMul+k]*p[OpScalar] + p[OpX+4*j+i]*p[OpBias+j];
            p[OpGrad+k] = p[OpPair+k] + p[OpCopy+k]*sum;
        }
    }
}
#endif
