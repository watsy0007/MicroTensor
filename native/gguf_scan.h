#ifndef MT_GGUF_SCAN_H
#define MT_GGUF_SCAN_H
#include <stdint.h>
/* Scan complete strings in a window of at most 65536 bytes.
 * Return (scanned << 32) | consumed. Incomplete prefix/payload is not consumed.
 * Caller validates file bounds and handles strings crossing windows. */
int64_t mt_gguf_scan_strings(const uint8_t *data, int64_t available, int64_t count);
#endif
