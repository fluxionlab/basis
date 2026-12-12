#ifndef BASIS_ABI_H
#define BASIS_ABI_H

#include "moonbit.h"

typedef struct {
    int32_t id;
    double width, height, baseline;
} BasisShape;

typedef struct {
    void *context;
    BasisShape (*measure)(void *, const uint16_t *, int32_t, double);
    void (*release)(void *, int32_t);
    int (*submit)(void *, const uint8_t *, int32_t);
    int32_t (*copied)(void);
} BasisCallbacks;

void basis_install(BasisCallbacks callbacks);
int32_t basis_shape(moonbit_string_t text, double size);
double basis_metric(int32_t field);
void basis_retire(int32_t id);
int32_t basis_copied(void);
int32_t basis_submit(moonbit_bytes_t frame, int32_t length);

int32_t basis_mount(int32_t generation, double width, double height, double scale);
int32_t basis_enqueue(int32_t instance, moonbit_bytes_t event, int32_t length, int32_t deferred);
int32_t basis_flush(int32_t instance);
int32_t basis_dispose(int32_t instance);
int32_t basis_stat(int32_t instance, int32_t field);

int32_t basis_resize(int32_t instance, double width, double height, double scale);
int32_t basis_editor_resize(int32_t instance, double width, double height, double scale,
                            double left, double top, double right, double bottom, double keyboard);
int32_t basis_reconnect(int32_t instance, int32_t generation, double width, double height, double scale);

#endif
