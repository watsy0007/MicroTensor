/* Compiler contract comparison: finite outputs, relative L2 and maximum
 * absolute error thresholds. Historical symbol name is retained. */
#ifndef MT_VALIDATE_M64_H
#define MT_VALIDATE_M64_H

#include <stdint.h>
#include <math.h>
#include <stdio.h>

static inline int64_t mt_m64_compare(
    const float *ref,
    const float *out,
    int64_t n
) {
    double norm = 0.0;
    double error = 0.0;
    double max_abs = 0.0;

    if (!ref || !out || n <= 0)
        return 0;

    for (int64_t i = 0; i < n; ++i) {
        const double a = ref[i];
        const double b = out[i];

        if (!isfinite(a) || !isfinite(b)) {
            fprintf(stderr,
                "Non-finite output at index %lld\n",
                (long long)i);
            return 0;
        }

        const double d = a - b;
        const double e = fabs(d);

        norm += a * a;
        error += d * d;

        if (e > max_abs)
            max_abs = e;
    }

    const double l2 =
        sqrt(error / fmax(norm, 1e-30));

    if (l2 <= 1e-5 && max_abs <= 1e-4)
        return 1;

    fprintf(stderr,
        "Mismatch: n=%lld relative_l2=%.9g max_abs=%.9g\n",
        (long long)n, l2, max_abs);

    return 0;
}

#endif
