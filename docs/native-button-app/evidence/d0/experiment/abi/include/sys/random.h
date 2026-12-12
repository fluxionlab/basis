#pragma once
#include <stdlib.h>
#include <errno.h>
static inline int getentropy(void *dst, size_t n) {
  if (n > 256) {
    errno = EIO;
    return -1;
  }
  arc4random_buf(dst, n);
  return 0;
}
