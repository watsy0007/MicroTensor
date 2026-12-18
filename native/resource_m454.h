#ifndef MT_RESOURCE_M454_H
#define MT_RESOURCE_M454_H

#include <stddef.h>

void *mt454_alloc(size_t bytes, int kind);
void mt454_free(void *ptr, int kind);

void mt454_acquire(int kind);
void mt454_release(int kind);

int mt454_live(int kind);
int mt454_acquired(int kind);
int mt454_released(int kind);

#endif
