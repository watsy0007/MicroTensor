#define _POSIX_C_SOURCE 200809L
#include "gguf_map.h"
#include <sys/mman.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <stddef.h>
struct mapping { void *data; size_t size; int fd; };
void *mt_gguf_map_open(const char *path) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return NULL;
    struct stat st;
    if (fstat(fd,&st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || (uintmax_t)st.st_size > PTRDIFF_MAX) { close(fd); return NULL; }
    struct mapping *m = malloc(sizeof *m);
    if (!m) { close(fd); return NULL; }
    m->size = (size_t)st.st_size;
    m->data = mmap(NULL,m->size,PROT_READ,MAP_PRIVATE,fd,0);
    if (m->data == MAP_FAILED) { free(m); close(fd); return NULL; }
    m->fd = fd;
    return m;
}
int mt_gguf_map_fd(void *map) { return ((struct mapping *)map)->fd; }
int64_t mt_gguf_map_size(void *map) { return (int64_t)((struct mapping *)map)->size; }
const uint8_t *mt_gguf_map_data(void *map) { return ((struct mapping *)map)->data; }
void mt_gguf_map_close(void *map) { struct mapping *m = map; munmap(m->data,m->size); close(m->fd); free(m); }
uint64_t mt_gguf_map_checksum(const uint8_t *p, int64_t n) {
    uint64_t h = UINT64_C(14695981039346656037);
    for (int64_t i=0;i<n;++i) { h ^= p[i]; h *= UINT64_C(1099511628211); }
    return h;
}
