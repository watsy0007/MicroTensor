#define _POSIX_C_SOURCE 200809L

#include "clock_m455.h"
#include <time.h>

int64_t mt455_now_ns(void)
{
    struct timespec ts;

    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
        return -1;

    return (int64_t)ts.tv_sec * INT64_C(1000000000)
         + (int64_t)ts.tv_nsec;
}
