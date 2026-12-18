#include "forward_profile.h"
#include "profile.h"
#include <string.h>
#define N 16
static int64_t totals[N], counts[N];
void mt_fp_reset(void) { memset(totals,0,sizeof totals); memset(counts,0,sizeof counts); }
int64_t mt_fp_begin(void) { return mt_now_ns(); }
int64_t mt_fp_end(int64_t stage, int64_t start) {
    int64_t end = mt_now_ns();
    if (stage < 0 || stage >= N || start < 0 || end < start || totals[stage] > INT64_MAX-(end-start) || counts[stage]==INT64_MAX) return -1;
    totals[stage] += end-start; counts[stage]++; return 0;
}
int64_t mt_fp_get(int64_t stage, int64_t field) {
    if (stage<0 || stage>=N || field<0 || field>1) return -1;
    return field ? counts[stage] : totals[stage];
}
