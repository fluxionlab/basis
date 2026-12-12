// Only for env.c when the iOS SDK has no sys/random.h. env.c splits
// requests into getentropy-sized chunks. Use the SDK's system CSPRNG.
#pragma once
#include <stdlib.h>
#include <errno.h>
static inline int getentropy(void *dst, size_t count) {
    if (count > 256) { errno = EIO; return -1; }
    arc4random_buf(dst, count);
    return 0;
}
