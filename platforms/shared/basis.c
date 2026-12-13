#include "basis.h"
#include <stdlib.h>
#include <string.h>
#include "wire.h"

static BasisHost *hosts;
static BasisHost *running;
static uint32_t generation;
static int submitting, submitted, published;
static int32_t copied;
// Borrowed only for the synchronous first apply. With no confirmed base,
// decoded controls are the only possible source of callbacks in this host.
static const BasisBatch *attaching;

// Inputs raised by the apply callback are copied before returning to the
// platform. Drain after the outermost flush, never re-enter the runtime.
typedef struct Pending {
    int32_t instance, length, deferred;
    uint8_t bytes[56 + 2 * EDITOR_UNITS];
    struct Pending *next;
} Pending;

static Pending *first, *last;

static BasisHost **lookup(BasisHost *host) {
    BasisHost **link = &hosts;
    while (*link && *link != host) link = &(*link)->next;
    return link;
}

static int dispatch(void *context, const uint8_t *bytes, int32_t length) {
    if (!running || submitting || submitted || context != running->context) return 0;
    submitting = 1;
    int ok = (running->submit ? running->submit : basis_commit)(context, bytes, length);
    submitting = 0;
    return ok;
}

static int32_t copied_count(void) {
    return copied;
}

static void begin(BasisHost *host) {
    running = host;
    basis_install((BasisCallbacks){host->context, host->measure, host->release, dispatch, copied_count, host->rich, host->canvas_hold});
}

static void end(void) {
    basis_install((BasisCallbacks){0});
    running = NULL;
}

int basis_decode(const BasisHost *host, const uint8_t *p, int32_t length, BasisBatch *out) {
    if (!host || !p || !out || host->base >= INT32_MAX || !host->generation ||
        host->generation > INT32_MAX || length < 32 || word(p) != 0x46534142 || word(p+4) != 1 ||
        word(p+8) != (uint32_t)length || word(p+12) != host->generation ||
        word(p+16) != host->base + 1 || word(p+20) != host->base || word(p+28) != 32) return 0;
    uint32_t count = word(p+24);
    if (!count || count > 5 || 32 + 48 * count != (uint32_t)length) return 0;
    BasisBatch batch = {.button_tag = host->button_tag, .label = host->label,
        .hidden = host->hidden, .reverse = host->reverse, .shared = host->shared};
    for (uint32_t i = 0; i < count; ++i) {
        const uint8_t *record = p + 32 + 48 * i;
        uint32_t tag = word(record+4), slot = tag & 3u, id = word(record+8);
        if (batch.ink_changed || word(record+12)) return 0;
        switch ((BasisCommand)word(record)) {
        case BASIS_STRUCTURE: {
            uint32_t next = word(record+20);
            if (i || tag != BASIS_COLUMN || id > 15 || word(record+16) != host->button_tag ||
                (next && (!host->button_tag || next < host->button_tag ||
                          next > INT32_MAX || (next & 3u) != BASIS_BUTTON))) return 0;
            for (int j = 24; j < 48; ++j) if (record[j]) return 0;
            batch.structure = 1;
            batch.button_tag = next;
            batch.label = id & 1u;
            batch.hidden = !!(id & 2u);
            batch.reverse = !!(id & 4u);
            batch.shared = !!(id & 8u);
            if ((batch.label && !host->label) || (batch.hidden && !next) ||
                ((batch.reverse || batch.shared) && (!next || !batch.label)) ||
                (batch.label == host->label && batch.hidden == host->hidden &&
                 batch.reverse == host->reverse && batch.shared == host->shared &&
                 next == host->button_tag)) return 0;
            continue;
        }
        case BASIS_INK:
            if (tag != BASIS_LABEL || !batch.label || id > 1) return 0;
            for (int j = 16; j < 48; ++j) if (record[j]) return 0;
            batch.ink_changed = 1;
            batch.tinted = (int)id;
            continue;
        case BASIS_VIEW:
            if (!slot || tag != (slot == BASIS_BUTTON ? batch.button_tag : slot) ||
                (slot == BASIS_BUTTON && batch.hidden) || (slot == BASIS_LABEL && !batch.label) ||
                (batch.changed & (1u << slot)) ||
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
    uint32_t required = 2u | (batch.label ? 4u : 0u) |
        (batch.button_tag && !batch.hidden ? 8u : 0u);
    if ((!host->base && batch.changed != required) ||
        (!host->button_framed && (required & 8u) && !(batch.changed & 8u))) return 0;
    *out = batch;
    return 1;
}

int basis_commit(void *context, const uint8_t *bytes, int32_t length) {
    if (!submitting || submitted || context != running->context) return 0;
    if (running->apply_canvas) {
        CanvasBatch batch;
        if (!canvas_decode(running, bytes, length, &batch)) return 0;
        submitted = 1;
        if (!running->apply_canvas(context, &batch)) return 0;
        running->canvases.caption = batch.caption;
        if (batch.board_only) running->canvases.frame[0] = (CanvasRect){0};
        for (int i = 0; i < batch.count; ++i) {
            const CanvasSurface *surface = &batch.items[i];
            CanvasGeometry *g = &running->canvases;
            g->width = surface->content_width;
            g->height = surface->content_height;
            g->scale = surface->scale;
            g->frame[surface->tag - CANVAS_CHART] = surface->frame;
        }
        running->base++;
        published = 1;
        return 1;
    }
    if (running->apply_editors) {
        EditorBatch candidate;
        if (!editor_decode(running, bytes, length, &candidate)) return 0;
        submitted = 1;
        if (!running->apply_editors(context, &candidate)) return 0;
        int closed = candidate.navigation.changed && (!candidate.navigation.page ||
            (running->navigation.drawer && !candidate.navigation.drawer));
        if (candidate.navigation.changed) {
            running->navigation = candidate.navigation.page ? candidate.navigation : (EditorNavigation){0};
        }
        running->editors = candidate.order;
        if (candidate.picture.changed) running->picture = candidate.picture;
        if (candidate.toolbar.changed) {
            running->toolbar = candidate.toolbar.flags;
            running->rich_title = candidate.toolbar.paragraph != 0;
        }
        if (candidate.correct_offset) running->windowed = 1;
        running->base++;
        published = 1;
        if (closed && running->feedback)
            running->feedback(context);
        return 1;
    }
    BasisBatch batch;
    if (!basis_decode(running, bytes, length, &batch)) return 0;
    submitted = 1;
    if (!running->base) attaching = &batch;
    int ok = running->apply(context, &batch);
    attaching = NULL;
    if (ok) {
        running->button_tag = batch.button_tag;
        running->label = batch.label;
        running->reverse = batch.reverse;
        running->hidden = batch.hidden;
        running->shared = batch.shared;
        running->button_framed = batch.button_tag && (!batch.hidden || running->button_framed);
        running->base++;
        published = 1;
    }
    return ok;
}

static int available(BasisHost *host) {
    return !running && host && host->measure && host->release &&
           (!!host->apply + !!host->apply_editors + !!host->apply_canvas == 1) &&
           !*lookup(host) && generation < INT32_MAX;
}

static void reset_topology(BasisHost *host) {
    host->editors = (EditorOrder){0};
    host->canvases = (CanvasGeometry){0};
    host->picture = (EditorPicture){0};
    host->navigation = (EditorNavigation){0};
    host->windowed = host->toolbar = host->rich_title = 0;
    host->last_scroll = 0;
    host->button_tag = BASIS_BUTTON;
    host->label = 1;
    host->hidden = host->reverse = host->shared = host->button_framed = 0;
}

int basis_open(BasisHost *host, double width, double height, double scale) {
    if (!available(host)) return 0;
    if (!generation) moonbit_init();
    host->generation = ++generation;
    host->instance = (int32_t)generation;
    host->sequence = host->base = 0;
    reset_topology(host);
    if (!basis_mount(host->instance, width, height, scale)) return 0;
    host->next = hosts;
    hosts = host;
    return 1;
}

int basis_replace(BasisHost *old, BasisHost *next, double width, double height, double scale) {
    if (!available(next) || !*lookup(old) || !!old->apply != !!next->apply ||
        !!old->apply_canvas != !!next->apply_canvas || (old->canvas_hold && !next->canvas_hold)) return 0;
    begin(old);
    int ok = basis_reconnect(old->instance, (int32_t)++generation, width, height, scale);
    end();
    if (!ok) return 0;
    next->generation = generation;
    next->instance = old->instance;
    next->sequence = old->sequence;
    next->base = 0;
    reset_topology(next);
    next->next = old->next;
    *lookup(old) = next;
    old->next = NULL;
    old->navigation = (EditorNavigation){0};
    return 1;
}

int basis_viewport(BasisHost *host, double width, double height, double scale) {
    return !running && *lookup(host) && basis_resize(host->instance, width, height, scale);
}

int basis_editor_viewport(BasisHost *host, double width, double height, double scale,
                          double left, double top, double right, double bottom, double keyboard) {
    return !running && host && *lookup(host) && host->apply_editors &&
        basis_editor_resize(host->instance, width, height, scale, left, top, right, bottom, keyboard);
}

int canvas_input(BasisHost *host, uint32_t source, int32_t tag, int32_t pointer,
                 CanvasInput kind, double x, double y) {
    if (running || !host || !*lookup(host) || !host->apply_canvas ||
        (!host->base && kind != CANVAS_CAPTION) || (kind == CANVAS_CAPTION && !host->canvas_hold) ||
        source != host->generation || host->sequence == INT32_MAX) return -1;
    int result = basis_canvas_input(host->instance, (int32_t)source, tag, pointer, kind, x, y);
    if (result >= 0) host->sequence++;
    return result;
}

int basis_press(BasisHost *host) {
    return basis_send(host, BASIS_PRESS, NULL, 0);
}

int basis_send(BasisHost *host, BasisEvent kind, const uint16_t *text, int32_t units) {
    if (!*lookup(host)) return 0;
    return basis_send_from(host, host->generation, host->sequence + 1, kind, text, units);
}

static int enqueue(int32_t instance, const uint8_t *event, int32_t length, int deferred) {
    moonbit_bytes_t bytes = moonbit_make_bytes_raw(length);
    memcpy(bytes, event, (size_t)length);
    int ok = basis_enqueue(instance, bytes, length, deferred);
    moonbit_decref(bytes);
    return ok;
}

static int deliver(BasisHost *host, const uint8_t *event, int32_t length) {
    if (submitting) {
        Pending *p = malloc(sizeof *p);
        if (!p) return 0;
        p->instance = host->instance;
        p->length = length;
        p->deferred = host == running && !published;
        if (p->deferred) ++copied;
        p->next = NULL;
        memcpy(p->bytes, event, (size_t)length);
        if (last) last->next = p;
        else first = p;
        last = p;
    } else if (!enqueue(host->instance, event, length, 0)) return 0;
    host->sequence++;
    return 1;
}

static uint32_t callback_slot(BasisHost *host, BasisEvent kind) {
    if (!*lookup(host) || !host->apply) return 0;
    const BasisBatch *first_frame = host == running ? attaching : NULL;
    if (!host->base && !first_frame) return 0;
    switch (kind) {
    case BASIS_PRESS: case BASIS_CANCEL:
        if (first_frame) return first_frame->hidden ? 0 : first_frame->button_tag;
        return host->hidden ? 0 : host->button_tag;
    case BASIS_TINT: case BASIS_CAPTION:
        return (first_frame ? first_frame->label : host->label) ? BASIS_LABEL : 0;
    case BASIS_REBIND: case BASIS_HIDE: case BASIS_SHOW: case BASIS_REORDER:
    case BASIS_REMOVEBUTTON: case BASIS_SHARE: case BASIS_REMOVELABEL:
        return BASIS_COLUMN;
    default: return 0;
    }
}

int basis_send_from(BasisHost *host, uint32_t source, uint32_t sequence,
                    BasisEvent kind, const uint16_t *text, int32_t units) {
    return basis_send_tagged(host, source, sequence, callback_slot(host, kind), kind, text, units);
}

int basis_send_tagged(BasisHost *host, uint32_t source, uint32_t sequence,
                      uint32_t tag, BasisEvent kind, const uint16_t *text, int32_t units) {
    if (!tag || tag != callback_slot(host, kind) || (running && !submitting) ||
        source != host->generation || host->sequence == INT32_MAX ||
        sequence != host->sequence + 1) return 0;
    if (kind == BASIS_CAPTION ? (!text || units < 1 || units > 64) : units != 0) return 0;
    // A queued caption must not reserve a sequence number if it cannot decode.
    for (int i = 0; i < units; ++i) {
        if (text[i] >= 0xd800 && text[i] < 0xdc00) {
            if (++i == units || text[i] < 0xdc00 || text[i] >= 0xe000) return 0;
        } else if (text[i] >= 0xdc00 && text[i] < 0xe000) return 0;
    }
    int32_t length = 32 + units * 2;
    uint32_t fields[] = {0x45534142, 1, (uint32_t)length, source,
                         sequence, tag, kind, (uint32_t)units};
    uint8_t event[160];
    for (unsigned i = 0; i < 32; ++i)
        event[i] = (uint8_t)(fields[i / 4] >> (8 * (i % 4)));
    for (int32_t i = 0; i < units; ++i) {
        event[32 + i * 2] = (uint8_t)text[i];
        event[33 + i * 2] = (uint8_t)(text[i] >> 8);
    }
    return deliver(host, event, length);
}

int editor_send(BasisHost *host, uint32_t source, int32_t tag, EditorEvent kind,
                const EditorValue *value, int32_t destination) {
    if (!*lookup(host) || !host->apply_editors || source != host->generation ||
        !host->base || host->sequence == INT32_MAX || (running && !submitting)) return 0;
    int found = 0;
    for (int i = 0; i < host->editors.count; ++i)
        if (host->editors.rows[i].tag == tag) found = 1;
    switch (kind) {
    case EDITOR_SNAPSHOT:
        if (!found || !editor_valid(value) || !value->version || destination) return 0;
        break;
    case EDITOR_DOWN: case EDITOR_CANCEL: case EDITOR_RELEASE: case EDITOR_ACTIVATE:
        if (host->navigation.page || !host->toolbar || tag || value || destination) return 0;
        break;
    case EDITOR_BACKGROUND: case EDITOR_FOREGROUND: case EDITOR_ACCENT: case EDITOR_DARK: case EDITOR_LIGHT:
        if (!host->toolbar || tag || value || destination) return 0;
        break;
    case EDITOR_FONTSCALE:
        if (!host->rich_title || tag || value || destination < 500 || destination > 4000) return 0;
        break;
    case EDITOR_REQUEST: case EDITOR_DECODED: return 0; // use editor_picture
    case EDITOR_OPENDRAWER:
    case EDITOR_BACKSTART: case EDITOR_BACKPROGRESS:
    case EDITOR_BACKCANCEL: case EDITOR_BACKCOMMIT: return 0; // use editor_back
    case EDITOR_SCROLL: return 0; // use editor_scroll for binary64 offsets
    case EDITOR_MOVE:
        if (!found || value || destination < 0 || destination >= host->editors.count) return 0;
        break;
    default: return 0;
    }
    int32_t length = value ? 56 + 2 * value->units : 32;
    uint32_t fields[] = {0x45534142, 2, (uint32_t)length, source, host->sequence + 1,
        (uint32_t)tag, kind, (uint32_t)(value ? value->units : destination),
        value ? (uint32_t)value->version : 0, value ? (uint32_t)value->start : 0,
        value ? (uint32_t)value->end : 0, value ? (uint32_t)value->marked_start : 0,
        value ? (uint32_t)value->marked_end : 0, value ? (uint32_t)value->focused : 0};
    uint8_t event[56 + 2 * EDITOR_UNITS];
    for (unsigned i = 0; i < sizeof fields; ++i)
        event[i] = (uint8_t)(fields[i/4] >> (8*(i%4)));
    if (value) for (int i = 0; i < value->units; ++i) {
        event[56 + 2*i] = (uint8_t)value->text[i];
        event[57 + 2*i] = (uint8_t)(value->text[i] >> 8);
    }
    return deliver(host, event, length);
}

int editor_picture(BasisHost *host, int32_t instance, uint32_t generation,
                   int32_t tag, EditorEvent kind, int32_t request, int32_t width, int32_t height) {
    if (!host || running || !*lookup(host) || host->instance != instance ||
        host->generation != generation || !host->rich_title || request <= 0 ||
        host->sequence == INT32_MAX || (kind != EDITOR_REQUEST && kind != EDITOR_DECODED)) return 0;
    if ((width || height) && (kind != EDITOR_DECODED || width < 1 || height < 1 ||
                             width > 16384 || height > 16384)) return 0;
    for (int i = 0; i < host->editors.count; ++i) {
        if (host->editors.rows[i].key != 1 || host->editors.rows[i].tag != tag) continue;
        uint32_t length = kind == EDITOR_REQUEST ? 32 : 40;
        uint32_t fields[] = {0x45534142, 2, length, generation, host->sequence + 1,
            (uint32_t)tag, kind, (uint32_t)request, (uint32_t)width, (uint32_t)height};
        uint8_t event[40];
        for (unsigned j = 0; j < length; ++j)
            event[j] = (uint8_t)(fields[j/4] >> (8*(j%4)));
        return deliver(host, event, (int32_t)length);
    }
    return 0;
}

int editor_back(BasisHost *host, int32_t instance, uint32_t source, int32_t page,
                EditorEvent kind, int32_t transaction, double progress) {
    return editor_back_at(host, instance, source, page, kind, transaction, progress, 0);
}

int editor_back_at(BasisHost *host, int32_t instance, uint32_t source, int32_t page,
                   EditorEvent kind, int32_t transaction, double progress, uint32_t sequence) {
    if (!host || !*lookup(host) || !host->apply_editors || !host->base ||
        host->instance != instance || source != host->generation || page <= 0 ||
        (sequence && sequence != host->sequence + 1) ||
        page != (host->navigation.drawer ? host->navigation.drawer : host->navigation.page) ||
        host->sequence == INT32_MAX || (running && !submitting) ||
        (kind == EDITOR_OPENDRAWER ? (host->navigation.drawer || host->navigation.transaction || transaction != 0) :
            (kind < EDITOR_BACKSTART || kind > EDITOR_BACKCOMMIT || transaction <= 0)) ||
        !(progress >= 0 && progress <= 1) || (kind != EDITOR_BACKPROGRESS && progress)) return 0;
    uint64_t bits;
    memcpy(&bits, &progress, sizeof bits);
    uint32_t length = kind == EDITOR_BACKPROGRESS ? 40 : 32;
    uint32_t fields[] = {0x45534142, 2, length, source, host->sequence + 1, (uint32_t)page,
        kind, (uint32_t)transaction, (uint32_t)bits, (uint32_t)(bits >> 32)};
    uint8_t event[40];
    for (unsigned i = 0; i < length; ++i)
        event[i] = (uint8_t)(fields[i/4] >> (8*(i%4)));
    return deliver(host, event, (int32_t)length);
}

int editor_scroll(BasisHost *host, uint32_t source, double offset) {
    if (!host || !*lookup(host) || !host->apply_editors || !host->windowed ||
        source != host->generation || !host->base || host->sequence == INT32_MAX ||
        (running && !submitting) || !isfinite(offset) || offset < 0) return 0;
    uint64_t bits;
    memcpy(&bits, &offset, sizeof bits);
    uint32_t fields[] = {0x45534142, 2, 40, source, host->sequence + 1,
        0, EDITOR_SCROLL, 0, (uint32_t)bits, (uint32_t)(bits >> 32)};
    uint8_t event[40];
    for (unsigned i = 0; i < sizeof event; ++i)
        event[i] = (uint8_t)(fields[i/4] >> (8*(i%4)));
    if (!deliver(host, event, sizeof event)) return 0;
    host->last_scroll = host->sequence;
    return 1;
}

int basis_tick(BasisHost *host) {
    if (running || !*lookup(host)) return 0;
    begin(host);
    submitted = published = copied = 0;
    int ok = basis_flush(host->instance);
    end();
    while (first) {
        Pending *p = first;
        first = p->next;
        if (!enqueue(p->instance, p->bytes, p->length, p->deferred)) ok = 0;
        free(p);
    }
    last = NULL;
    return ok;
}

int basis_close(BasisHost *host) {
    if (running || !*lookup(host)) return 0;
    begin(host);
    int clean = basis_dispose(host->instance);
    end();
    *lookup(host) = host->next;
    host->next = NULL;
    host->editors = (EditorOrder){0};
    host->canvases = (CanvasGeometry){0};
    host->picture = (EditorPicture){0};
    host->navigation = (EditorNavigation){0};
    host->windowed = host->toolbar = host->rich_title = 0;
    host->last_scroll = 0;
    host->generation = 0;
    return clean;
}
