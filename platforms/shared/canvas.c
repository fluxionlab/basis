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
// solid rectangles, a final text run and one level of translation. Reject unsupported paint,
// transforms and records before the host gets access to the candidate.
static int surface(const uint8_t *p, uint32_t remaining, CanvasSurface *out) {
    CanvasSurface b = {.tag = (int32_t)word(p), .content_width = number(p+8),
        .content_height = number(p+16), .frame = rect(p+24), .scale = number(p+56)};
    if (!isfinite(b.content_width) || !isfinite(b.content_height) ||
        !inside(b.frame, b.content_width, b.content_height) || !(b.scale > 0 && b.scale <= 64) ||
        !(round(b.frame.width*b.scale) >= 1 && round(b.frame.width*b.scale) <= 16384) ||
        !(round(b.frame.height*b.scale) >= 1 && round(b.frame.height*b.scale) <= 10240)) return 0;
    p += 64;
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
        case 9: { // DrawRectFill, straight RGBA
            if (b.paragraph || size != 80 || word(p+40) != 1 || word(p+44)) return 0;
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
        case 16: { // DrawTextRun: black, no baseline override or decorations
            if (b.tag != CANVAS_CHART || b.paragraph || !translated || size != 136 ||
                !word(p+8) || word(p+8) > INT32_MAX || word(p+12) || number(p+16) ||
                number(p+56) || number(p+64) || number(p+72) || number(p+80) != 1 ||
                word(p+88) || word(p+92) || number(p+96) || number(p+104) ||
                number(p+112) || number(p+120) || number(p+128) != 1) return 0;
            b.ink = rect(p+24);
            b.ink.x += tx;
            b.ink.y += ty;
            if (b.ink.x != 112 || b.ink.y != 16 || b.ink.width != 32 || b.ink.height != 32) return 0;
            b.paragraph = (int32_t)word(p+8);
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

// Decode the whole batch before calling the host. Neither sibling may be
// published on a stale or malformed second record.
int canvas_decode(const BasisHost *host, const uint8_t *p, int32_t length, CanvasBatch *out) {
    if (!host || !p || !out || !host->generation || host->generation > INT32_MAX ||
        host->base >= INT32_MAX || length < 32 || word(p) != 0x46534142 || word(p+4) != 3 ||
        word(p+8) != (uint32_t)length || word(p+12) != host->generation ||
        word(p+16) != host->base+1 || word(p+20) != host->base || word(p+28) != 32) return 0;
    uint32_t count = word(p+24), remaining = (uint32_t)length-32;
    out->board_only = (count & 0x10000u) != 0;
    int caption = (count & 0x20000u) != 0;
    count &= ~0x30000u;
    p += 32;
    const CanvasCaption *prior = &host->canvases.caption;
    out->caption = (CanvasCaption){0};
    if (caption) {
        if (remaining < 48 || out->board_only || word(p+12) != host->generation ||
            (word(p) != 65540 && word(p) != 131076) || (int32_t)word(p) < prior->tag ||
            !word(p+4) || word(p+4) > INT32_MAX || (word(p+8) && word(p+8) != word(p+4))) return 0;
        CanvasRect frame = rect(p+16);
        out->caption = (CanvasCaption){(int32_t)word(p), (int32_t)word(p+4), (int32_t)word(p+8), frame};
        p += 48;
        remaining -= 48;
    } else if (prior->tag && !out->board_only) return 0;
    int attached = host->base && host->canvases.frame[0].width > 0;
    if (out->board_only) {
        if (count > 1 || (!count && !attached)) return 0;
    } else if ((!attached && host->base) || count > 2 || (!host->base && count != 2) ||
               (!count && (!caption || out->caption.label || prior->label != out->caption.paragraph ||
                           prior->tag != out->caption.tag))) return 0;
    out->count = (int)count;
    for (uint32_t i = 0; i < count; ++i) {
        if (remaining < 88) return 0;
        uint32_t tag = word(p), n = word(p+4);
        CanvasSurface *b = &out->items[i];
        if (out->board_only && tag != CANVAS_BOARD) return 0;
        if ((tag != CANVAS_CHART && tag != CANVAS_BOARD) || (count == 2 && tag != CANVAS_CHART+i)
            || n < 24 || n > remaining-64 || !surface(p, n, b)) return 0;
        if (b->paragraph && b->paragraph != out->caption.paragraph) return 0;
        if (caption && tag == CANVAS_CHART && !b->paragraph && b->damage_count == 1 &&
            b->damage[0].width == 256 && b->damage[0].height == 160) return 0;
        if (i && (b->content_width != out->items[0].content_width ||
                  b->content_height != out->items[0].content_height ||
                  b->scale != out->items[0].scale)) return 0;
        const CanvasGeometry *g = &host->canvases;
        CanvasRect old = g->frame[tag-CANVAS_CHART];
        int resize = !host->base || b->scale != g->scale || old.x != b->frame.x ||
            old.y != b->frame.y || old.width != b->frame.width || old.height != b->frame.height;
        if (count == 1 && !out->board_only && (resize || b->content_width != g->width || b->content_height != g->height)) return 0;
        if ((resize || b->content_width != g->width || b->content_height != g->height) && (b->damage_count != 1 || b->damage[0].width != 256 ||
                       b->damage[0].height != 160)) return 0;
        p += 64+n;
        remaining -= 64+n;
    }
    if (caption && !inside(out->caption.frame,
            count ? out->items[0].content_width : host->canvases.width,
            count ? out->items[0].content_height : host->canvases.height)) return 0;
    return remaining == 0;
}
