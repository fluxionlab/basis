#include "abi.h"

// Installed for one non-reentrant UI-thread call only. No MoonBit object survives a callback in the stub.
static BasisCallbacks host;
static BasisShape last;

void basis_install(BasisCallbacks callbacks) {
    host = callbacks;
    last = (BasisShape){0};
}

int32_t basis_shape(moonbit_string_t text, double size) {
    last = host.measure(host.context, text, (int32_t)Moonbit_array_length(text), size);
    if (last.id <= 0 || !isfinite(last.width) || last.width < 0 ||
        !isfinite(last.height) || last.height <= 0 || !isfinite(last.baseline) ||
        last.baseline < 0 || last.baseline > last.height) {
        if (last.id > 0) host.release(host.context, last.id);
        last = (BasisShape){0};
    }
    return last.id;
}

double basis_metric(int32_t field) {
    return field == 0 ? last.width : field == 1 ? last.height : last.baseline;
}

void basis_retire(int32_t id) {
    host.release(host.context, id);
}

int32_t basis_copied(void) {
    return host.copied ? host.copied() : 0;
}

int32_t basis_submit(moonbit_bytes_t frame, int32_t length) {
    return length >= 0 && (int32_t)Moonbit_array_length(frame) == length &&
           host.submit(host.context, frame, length);
}
