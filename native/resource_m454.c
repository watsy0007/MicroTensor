#include "resource_m454.h"

#include <assert.h>
#include <stdlib.h>

static int acquired[3];
static int released[3];

void mt454_acquire(int kind)
{
    assert(kind >= 0 && kind < 3);
    ++acquired[kind];
}

void mt454_release(int kind)
{
    assert(kind >= 0 && kind < 3);
    assert(acquired[kind] > released[kind]);
    ++released[kind];
}

void *mt454_alloc(size_t bytes, int kind)
{
    void *p = malloc(bytes);

    if (p)
        mt454_acquire(kind);

    return p;
}

void mt454_free(void *ptr, int kind)
{
    if (ptr) {
        free(ptr);
        mt454_release(kind);
    }
}

int mt454_live(int kind)
{
    assert(kind >= 0 && kind < 3);
    return acquired[kind] - released[kind];
}

int mt454_acquired(int kind)
{
    assert(kind >= 0 && kind < 3);
    return acquired[kind];
}

int mt454_released(int kind)
{
    assert(kind >= 0 && kind < 3);
    return released[kind];
}
