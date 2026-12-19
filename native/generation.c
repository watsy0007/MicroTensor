#include "generation.h"
#include <math.h>
int64_t mt_greedy_token(const float *logits, int64_t n) {
    if (!logits || n <= 0) return -1;
    int64_t best = 0;
    for (int64_t i = 0; i < n; ++i) {
        if (!isfinite(logits[i])) return -1;
        if (logits[i] > logits[best]) best = i;
    }
    return best;
}
