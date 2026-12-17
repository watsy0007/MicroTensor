#ifndef MT_CPU_FEATURES_H
#define MT_CPU_FEATURES_H
#include <stdint.h>
/* Float modes: 0 generic, 1 HalfVec. Integer modes: 0 scalar, 2 Vec1, 5 Vec2 HW. */
int mt_runtime_float_backend(void);
int mt_runtime_int_backend(void);
int mt_runtime_float_matvec(int,const uint8_t*,int64_t,const float*,int64_t,float*,int64_t);
int mt_runtime_int_matvec(int,const uint8_t*,int64_t,const int8_t*,const float*,int64_t,float*,int64_t);
#endif
