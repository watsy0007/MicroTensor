#ifndef MT_METAL_RUNTIME_H
#define MT_METAL_RUNTIME_H
#include <stddef.h>
typedef struct MTMetal MTMetal;
typedef struct MTMetalBuffer MTMetalBuffer;
MTMetal *mt_metal_create(void);
void mt_metal_destroy(MTMetal *ctx);
MTMetalBuffer *mt_metal_buffer_alloc(MTMetal *ctx, size_t bytes);
/* Borrowed writable, page-aligned memory; caller retains ownership until free. */
MTMetalBuffer *mt_metal_buffer_wrap(MTMetal *ctx, void *ptr, size_t bytes);
/* Owns a separate private file mapping until Metal releases the buffer. */
MTMetalBuffer *mt_metal_buffer_file(MTMetal *ctx, int fd, size_t bytes);
void *mt_metal_buffer_data(MTMetalBuffer *buffer);
void mt_metal_buffer_free(MTMetalBuffer *buffer);
/* Synchronous test kernel; repeats encoded into one command buffer. */
int mt_metal_add_one(MTMetal *ctx, MTMetalBuffer *buffer, size_t count, unsigned repeats);
#endif
