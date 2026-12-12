#ifndef BASIS_H
#define BASIS_H
#include "abi.h"

// Slot 1 owns slots 2 and 3. Only read slots whose bit is set in changed.
enum { BASIS_COLUMN = 1, BASIS_LABEL = 2, BASIS_BUTTON = 3 };
typedef struct {
    double x, y, width, height;
    int32_t paragraph;
} BasisView;
typedef struct {
    uint32_t changed;
    BasisView views[4];
} BasisBatch;

typedef struct {
    void *context;
    BasisShape (*measure)(void *, const uint16_t *, int32_t, double);
    void (*release)(void *, int32_t);
    // Verify all platform references before changing any UI. Copy retained data.
    int (*apply)(void *, const BasisBatch *);
    uint32_t generation, sequence, base;
} BasisHost;

// All entries and callbacks execute serially on the UI thread.
// The host and context remain valid from open through close.
int basis_open(BasisHost *host, double width, double height, double scale);
int basis_press(BasisHost *host);
int basis_tick(BasisHost *host);
int basis_close(BasisHost *host);
int basis_decode(const BasisHost *host, const uint8_t *bytes, int32_t length, BasisBatch *batch);
#endif
