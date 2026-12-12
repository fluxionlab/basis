#ifndef BASIS_WIRE_H
#define BASIS_WIRE_H
#include <stdint.h>
#include <string.h>

static uint32_t word(const uint8_t *p) {
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static inline double number(const uint8_t *p) {
    _Static_assert(sizeof(double) == 8, "binary64 required");
    uint64_t bits = word(p) | (uint64_t)word(p + 4) << 32;
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

#endif
