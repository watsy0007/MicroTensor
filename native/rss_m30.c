#include "rss_m30.h"
#include <stdio.h>
#include <unistd.h>
#include <limits.h>
int64_t mt_current_rss(void) {
    FILE *f = fopen("/proc/self/statm", "r");
    unsigned long long total, resident;
    if (!f) return -1;
    int n = fscanf(f, "%llu %llu", &total, &resident);
    fclose(f);
    long page = sysconf(_SC_PAGESIZE);
    if (n != 2 || page <= 0 || resident > INT64_MAX/(unsigned long long)page) return -1;
    return (int64_t)resident * page;
}
