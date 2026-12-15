#define _POSIX_C_SOURCE 200809L
#include "profile.h"
#include <time.h>
#include <sys/resource.h>
int64_t mt_now_ns(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return -1;
    return (int64_t)t.tv_sec * INT64_C(1000000000) + t.tv_nsec;
}
int64_t mt_peak_rss_bytes(void) {
    struct rusage r;
    if (getrusage(RUSAGE_SELF, &r) != 0) return -1;
#ifdef __APPLE__
    return r.ru_maxrss;
#else
    return (int64_t)r.ru_maxrss * 1024;
#endif
}
