#include "abi.h"

// Installed for one non-reentrant UI-thread call only. No MoonBit object survives a callback in the stub.
static BasisCallbacks host;
static BasisShape last;

void basis_install(BasisCallbacks callbacks) {
    host = callbacks;
    last = (BasisShape){0};
}

static int32_t checked(BasisShape value) {
    last = value;
    if (last.id <= 0 || !isfinite(last.width) || last.width < 0 ||
        !isfinite(last.height) || last.height <= 0 || !isfinite(last.baseline) ||
        last.baseline < 0 || last.baseline > last.height) {
        if (last.id > 0) host.release(host.context, last.id);
        last = (BasisShape){0};
    }
    return last.id;
}

int32_t basis_shape(moonbit_string_t text, double size) {
    return checked(host.measure(host.context, text, (int32_t)Moonbit_array_length(text), size));
}

int32_t basis_rich_shape(moonbit_string_t text, double size, moonbit_bytes_t runs) {
    last = (BasisShape){0};
    int32_t bytes = (int32_t)Moonbit_array_length(runs);
    int32_t n = (int32_t)Moonbit_array_length(text);
    if (!host.rich || n < 1 || n > 255 || bytes < 4 || bytes > 128 || bytes % 4 ||
        !(size >= 8 && size <= 64)) return 0;
    BasisRun spans[32];
    int32_t cursor = 0;
    for (int32_t i = 0; i < bytes; i += 4) {
        BasisRun r = {runs[i], runs[i+1], runs[i+2], runs[i+3]};
        if (r.start != cursor || r.end <= cursor || r.end > n || !r.size || r.bold > 1 ||
            (text[cursor] >= 0xdc00 && text[cursor] <= 0xdfff)) return 0;
        spans[i/4] = r;
        cursor = r.end;
    }
    if (cursor != n) return 0;
    return checked(host.rich(host.context, text, n, size, spans, bytes / 4));
}

double basis_metric(int32_t field) {
    return field == 0 ? last.width : field == 1 ? last.height : last.baseline;
}

void basis_retire(int32_t id) {
    host.release(host.context, id);
}

void basis_canvas_hold(int32_t change) {
    host.canvas_hold(host.context, change);
}

int32_t basis_copied(void) {
    return host.copied ? host.copied() : 0;
}

int32_t basis_submit(moonbit_bytes_t frame, int32_t length) {
    return length >= 0 && (int32_t)Moonbit_array_length(frame) == length &&
           host.submit(host.context, frame, length);
}
