/* Read-only GGUF file mapping. The handle owns the mapping and file descriptor;
 * data and fd are borrowed until mt_gguf_map_close. */
#ifndef MT_GGUF_MAP_H
#define MT_GGUF_MAP_H
#include <stdint.h>
void *mt_gguf_map_open(const char *path);
int mt_gguf_map_fd(void *map);
int64_t mt_gguf_map_size(void *map);
const uint8_t *mt_gguf_map_data(void *map);
void mt_gguf_map_close(void *map);
uint64_t mt_gguf_map_checksum(const uint8_t *p, int64_t n);
#endif
