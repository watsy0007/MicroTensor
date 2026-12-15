#include "byte_output.h"
#include <stdio.h>

int64_t mt_put_byte(int64_t b) {
    if (b < 0 || b > 255)
        return -1;

    return putchar((int)b) == EOF ? -1 : 0;
}

int64_t mt_flush_stdout(void) {
    return fflush(stdout) == 0 ? 0 : -1;
}
