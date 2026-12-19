#ifndef MT_VALIDATION_H
#define MT_VALIDATION_H

#include <stdint.h>

int mt_validate_f32(
    const float *data,
    int64_t n
);

int mt_validate_write_f32(
    const float *data,
    int64_t n
);

#endif
