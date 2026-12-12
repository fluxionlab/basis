#include "basis.h"
#include <string.h>

static BasisHost *active;
static uint32_t generation;
static int busy;

static uint32_t word(const uint8_t *p) {
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static double number(const uint8_t *p) {
    _Static_assert(sizeof(double) == 8, "binary64 required");
    uint64_t bits = word(p) | (uint64_t)word(p + 4) << 32;
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

int basis_decode(const BasisHost *host, const uint8_t *p, int32_t length, BasisBatch *out) {
    if (!host || !p || !out || length < 32 || word(p) != 0x46534142 || word(p+4) != 1 ||
        word(p+8) != (uint32_t)length || word(p+12) != host->generation ||
        word(p+16) != host->base + 1 || word(p+20) != host->base || word(p+28)) return 0;
    uint32_t count = word(p+24);
    if (!count || count > 3 || 32 + 40 * count != (uint32_t)length) return 0;
    BasisBatch batch = {0};
    for (uint32_t i = 0; i < count; ++i) {
        const uint8_t *record = p + 32 + 40 * i;
        uint32_t slot = word(record), id = word(record+4);
        if (slot < 1 || slot > 3 || (batch.changed & (1u << slot)) ||
            id > INT32_MAX || (slot == BASIS_LABEL) != (id != 0)) return 0;
        BasisView view = {number(record+8), number(record+16),
                          number(record+24), number(record+32), (int32_t)id};
        if (!isfinite(view.x) || !isfinite(view.y) || !isfinite(view.width) ||
            !isfinite(view.height) || view.width <= 0 || view.height <= 0 ||
            !isfinite(view.x + view.width) || !isfinite(view.y + view.height)) return 0;
        batch.views[slot] = view;
        batch.changed |= 1u << slot;
    }
    if (!host->base && count != 3) return 0;
    *out = batch;
    return 1;
}

static int submit(void *context, const uint8_t *bytes, int32_t length) {
    BasisBatch batch;
    if (context != active->context || !basis_decode(active, bytes, length, &batch) ||
        !active->apply(context, &batch)) return 0;
    active->base++;
    return 1;
}

int basis_open(BasisHost *host, double width, double height, double scale) {
    if (!host || !host->measure || !host->release || !host->apply || active ||
        generation == INT32_MAX) return 0;
    if (!generation) moonbit_init();
    host->generation = ++generation;
    host->sequence = host->base = 0;
    if (!basis_mount((int32_t)generation, width, height, scale)) return 0;
    active = host;
    basis_install((BasisCallbacks){host->context, host->measure, host->release, submit});
    return 1;
}

int basis_press(BasisHost *host) {
    if (!host || host != active || busy || host->sequence == INT32_MAX) return 0;
    uint32_t fields[] = {0x45534142, 1, 32, host->generation, host->sequence + 1, BASIS_BUTTON, 1, 0};
    uint8_t event[32];
    for (unsigned i = 0; i < sizeof event; ++i)
        event[i] = (uint8_t)(fields[i / 4] >> (8 * (i % 4)));
    moonbit_bytes_t bytes = moonbit_make_bytes_raw(sizeof event);
    memcpy(bytes, event, sizeof event);
    int ok = basis_enqueue(bytes, sizeof event);
    moonbit_decref(bytes);
    if (ok) host->sequence++;
    return ok;
}

int basis_tick(BasisHost *host) {
    if (!host || host != active || busy) return 0;
    busy = 1;
    int ok = basis_flush();
    busy = 0;
    return ok;
}

int basis_close(BasisHost *host) {
    if (!host || host != active || busy) return 0;
    busy = 1;
    int clean = basis_dispose();
    basis_install((BasisCallbacks){0});
    active = NULL;
    busy = 0;
    return clean;
}
