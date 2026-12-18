// GCC may call these two by itself, and there is no C library.
#include <stddef.h>

void *memcpy(void *to, const void *from, size_t size)
{
    char *t = to;
    const char *f = from;
    while (size--)
        *t++ = *f++;
    return to;
}

void *memset(void *to, int value, size_t size)
{
    char *t = to;
    while (size--)
        *t++ = (char)value;
    return to;
}
