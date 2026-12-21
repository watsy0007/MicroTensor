/* Generated elementwise kernel lookup and execution ABI. Historical symbol
 * names are retained for compatibility with generated code. */
#ifndef MT_GENERATED_M61_H
#define MT_GENERATED_M61_H
#include <stdint.h>
int64_t mt_m61_find(const char *key);
void mt_m61_run(int64_t id, float *out, float **table, int64_t n);
#endif
