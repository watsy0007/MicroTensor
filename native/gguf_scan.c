#include "gguf_scan.h"
#include <stddef.h>
int64_t mt_gguf_scan_strings(const uint8_t *data, int64_t available, int64_t count) {
    if (!data || available < 0 || available > 65536 || count < 0) return -1;
    size_t pos = 0, end = (size_t)available;
    uint64_t scanned = 0;
    while (scanned < (uint64_t)count && end - pos >= 8) {
        uint64_t len = 0;
        for (unsigned i = 0; i < 8; ++i)
            len |= (uint64_t)data[pos+i] << (8*i);
        if (len > end - pos - 8) break;
        pos += 8 + (size_t)len;
        ++scanned;
    }
    return (int64_t)((scanned << 32) | pos);
}
