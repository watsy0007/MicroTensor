#include "validation.h"

#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>
#include <math.h>
#include <float.h>

_Static_assert(sizeof(float) == 4, "Float32 required");
_Static_assert(FLT_RADIX == 2, "Binary float required");
_Static_assert(FLT_MANT_DIG == 24, "IEEE Float32 required");
_Static_assert(FLT_MAX_EXP == 128, "IEEE Float32 required");

int mt_validate_f32(
    const float *data,
    int64_t n
) {
    if (!data || n < 0)
        return -1;

    if ((uint64_t)n > SIZE_MAX / sizeof(float))
        return -1;

    for (int64_t i = 0; i < n; ++i) {
        if (!isfinite(data[i]))
            return -2;
    }

    return 0;
}

int mt_validate_write_f32(
    const float *data,
    int64_t n
) {
    int rc = mt_validate_f32(data, n);

    if (rc != 0)
        return rc;

    const char *path = getenv("MT_VALIDATION_BIN");

    if (!path || !*path)
        return -3;

    FILE *f = fopen(path, "ab");

    if (!f)
        return -4;

    size_t written = fwrite(
        data,
        sizeof(float),
        (size_t)n,
        f
    );

    int closed = fclose(f);

    if (written != (size_t)n || closed != 0)
        return -5;

    return 0;
}
