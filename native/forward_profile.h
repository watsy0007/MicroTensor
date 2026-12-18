#ifndef MT_FORWARD_PROFILE_H
#define MT_FORWARD_PROFILE_H
#include <stdint.h>
int64_t mt_fp_begin(void);
int64_t mt_fp_end(int64_t stage, int64_t start);
int64_t mt_fp_get(int64_t stage, int64_t field);
void mt_fp_reset(void);
#endif
