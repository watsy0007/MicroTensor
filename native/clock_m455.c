#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#else
#define _POSIX_C_SOURCE 200809L
#endif

#include "clock_m455.h"
#include <time.h>
#include <sys/resource.h>

int64_t mt455_now_ns(void)
{
    struct timespec ts;

    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
        return -1;

    return (int64_t)ts.tv_sec * INT64_C(1000000000)
         + (int64_t)ts.tv_nsec;
}

int64_t mt455_peak_rss(void)
{
    struct rusage r;

    if (getrusage(RUSAGE_SELF, &r) != 0)
        return -1;

#ifdef __APPLE__
    return (int64_t)r.ru_maxrss;
#else
    return (int64_t)r.ru_maxrss * 1024;
#endif
}
