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
        word(p+16) != host->base + 1 || word(p+20) != host->base || word(p+28) != 32) return 0;
    uint32_t count = word(p+24);
    if (!count || count > 4 || 32 + 48 * count != (uint32_t)length) return 0;
    BasisBatch batch = {0};
    for (uint32_t i = 0; i < count; ++i) {
        const uint8_t *record = p + 32 + 48 * i;
        uint32_t slot = word(record+4), id = word(record+8);
        if (batch.ink_changed || word(record+12)) return 0;
        switch ((BasisCommand)word(record)) {
        case BASIS_INK:
            if (!host->base || slot != BASIS_LABEL || id > 1) return 0;
            for (int j = 16; j < 48; ++j) if (record[j]) return 0;
            batch.ink_changed = 1;
            batch.tinted = (int)id;
            continue;
        case BASIS_VIEW:
            if (slot < 1 || slot > 3 || (batch.changed & (1u << slot)) ||
                id > INT32_MAX || (slot == BASIS_LABEL) != (id != 0)) return 0;
            break;
        default: return 0;
        }
        BasisView view = {number(record+16), number(record+24),
                          number(record+32), number(record+40), (int32_t)id};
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

int basis_commit(void *context, const uint8_t *bytes, int32_t length) {
    BasisBatch batch;
    if (!busy || !active || context != active->context || !basis_decode(active, bytes, length, &batch) ||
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
    basis_install((BasisCallbacks){host->context, host->measure, host->release, basis_commit});
    return 1;
}

int basis_press(BasisHost *host) {
    return basis_send(host, BASIS_PRESS, NULL, 0);
}

int basis_send(BasisHost *host, BasisEvent kind, const uint16_t *text, int32_t units) {
    if (!host || host != active || busy || host->sequence == INT32_MAX) return 0;
    uint32_t slot;
    switch (kind) {
    case BASIS_PRESS: case BASIS_CANCEL: slot = BASIS_BUTTON; break;
    case BASIS_TINT: case BASIS_CAPTION: slot = BASIS_LABEL; break;
    default: return 0;
    }
    if (kind == BASIS_CAPTION ? (!text || units < 1 || units > 64) : units != 0) return 0;
    int32_t length = 32 + units * 2;
    uint32_t fields[] = {0x45534142, 1, (uint32_t)length, host->generation,
                         host->sequence + 1, slot, kind, (uint32_t)units};
    uint8_t event[160];
    for (unsigned i = 0; i < 32; ++i)
        event[i] = (uint8_t)(fields[i / 4] >> (8 * (i % 4)));
    for (int32_t i = 0; i < units; ++i) {
        event[32 + i * 2] = (uint8_t)text[i];
        event[33 + i * 2] = (uint8_t)(text[i] >> 8);
    }
    moonbit_bytes_t bytes = moonbit_make_bytes_raw(length);
    memcpy(bytes, event, (size_t)length);
    int ok = basis_enqueue(bytes, length);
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
