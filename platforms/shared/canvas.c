#include "basis.h"
#include "wire.h"
#include <math.h>

static CanvasRect rect(const uint8_t *p) {
    return (CanvasRect){number(p), number(p+8), number(p+16), number(p+24)};
}

static int inside(CanvasRect r, double w, double h) {
    // Match layout's snapped edge difference, including a shared right edge.
    return r.x >= 0 && r.y >= 0 && r.width > 0 && r.height > 0 &&
           r.width <= w - r.x && r.height <= h - r.y;
}

// Basis frame v3 carries an aligned locus wire v1 frame. The chart emits
// solid rectangles and one level of translation. Reject unsupported paint,
// transforms and records before the host gets access to the candidate.
int canvas_decode(const BasisHost *host, const uint8_t *p, int32_t length, CanvasBatch *out) {
    if (!host || !p || !out || !host->generation || host->generation > INT32_MAX ||
        host->base >= INT32_MAX || length < 120 || word(p) != 0x46534142 || word(p+4) != 3 ||
        word(p+8) != (uint32_t)length || word(p+12) != host->generation ||
        word(p+16) != host->base+1 || word(p+20) != host->base ||
        word(p+24) != 1 || word(p+28) != 32 || word(p+32) != CANVAS_CHART ||
        word(p+36) != (uint32_t)length-96) return 0;
    CanvasBatch b = {.tag = (int32_t)word(p+32), .content_width = number(p+40),
        .content_height = number(p+48), .frame = rect(p+56), .scale = number(p+88)};
    if (!isfinite(b.content_width) || !isfinite(b.content_height) ||
        !inside(b.frame, b.content_width, b.content_height) || !(b.scale > 0 && b.scale <= 64)) return 0;
    p += 96;
    uint32_t remaining = (uint32_t)length-96;
    if (word(p) != 0x5344434c || word(p+4) != 1 || !word(p+8) ||
        word(p+8) > CANVAS_MAX_DAMAGE || word(p+12) > CANVAS_MAX_OPS ||
        word(p+16) != remaining || word(p+20) != 0) return 0;
    b.damage_count = (int32_t)word(p+8);
    b.op_count = (int32_t)word(p+12);
    p += 24;
    remaining -= 24;
    for (int i = 0; i < b.damage_count; ++i) {
        if (remaining < 32 || !inside(b.damage[i] = rect(p), 256, 160)) return 0;
        p += 32;
        remaining -= 32;
    }
    if (!host->base && (b.damage_count != 1 || b.damage[0].width != 256 ||
                        b.damage[0].height != 160)) return 0;
    double tx = 0, ty = 0;
    int translated = 0;
    for (int i = 0; i < b.op_count; ++i) {
        if (remaining < 8) return 0;
        uint32_t size = word(p+4);
        if (size > remaining) return 0;
        switch (word(p)) {
        case 1: // PushTransform
            if (translated || size != 56 || number(p+8) != 1 || number(p+16) ||
                number(p+24) || number(p+32) != 1) return 0;
            tx = number(p+40);
            ty = number(p+48);
            if (!isfinite(tx) || !isfinite(ty)) return 0;
            translated = 1;
            break;
        case 2: // PopTransform
            if (!translated || size != 8) return 0;
            tx = ty = 0;
            translated = 0;
            break;
        case 9: { // DrawRectFill, solid opaque RGBA
            if (size != 80 || word(p+40) != 1 || word(p+44) || number(p+72) != 1) return 0;
            CanvasRect r = rect(p+8);
            r.x += tx;
            r.y += ty;
            if (!inside(r, 256, 160)) return 0;
            uint32_t rgba = 0;
            for (int j = 0; j < 4; ++j) {
                double value = number(p+48+j*8);
                if (!(value >= 0 && value <= 1)) return 0;
                rgba = rgba << 8 | (uint32_t)(value*255 + 0.5);
            }
            b.fills[b.fill_count++] = (CanvasFill){r, rgba};
            break;
        }
        default: return 0;
        }
        p += size;
        remaining -= size;
    }
    if (remaining || translated) return 0;
    *out = b;
    return 1;
}
