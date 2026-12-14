#include "basis.h"
#include "wire.h"

int editor_valid(const EditorValue *v) {
    if (!v || v->units < 0 || v->units > EDITOR_UNITS || v->version < 0 ||
        v->start < 0 || v->end < v->start || v->end > v->units ||
        (v->focused != 0 && v->focused != 1)) return 0;
    if (!(v->marked_start == -1 && v->marked_end == -1) &&
        (v->marked_start < 0 || v->marked_end < v->marked_start || v->marked_end > v->units))
        return 0;
    for (int i = 0; i < v->units; ++i) {
        if (v->text[i] >= 0xd800 && v->text[i] < 0xdc00) {
            if (++i == v->units || v->text[i] < 0xdc00 || v->text[i] >= 0xe000) return 0;
        } else if (v->text[i] >= 0xdc00 && v->text[i] < 0xe000) return 0;
    }
    return 1;
}

static int locate(const EditorOrder *order, int32_t tag) {
    for (int i = 0; i < order->count; ++i)
        if (tag == order->rows[i].tag) return i;
    return -1;
}

static int decode_order(EditorOrder *order, const EditorOrder *old, const uint8_t *p, uint32_t size) {
    if (size > 8 + 8 * EDITOR_ROWS) return 0;
    order->count = 0;
    for (uint32_t i = 8; i < size; i += 8) {
        int32_t key = (int32_t)word(p+i), tag = (int32_t)word(p+i+4);
        if (key <= 0 || tag <= 0 || locate(order, tag) >= 0) return 0;
        for (int j = 0; j < order->count; ++j)
            if (order->rows[j].key == key) return 0;
        int earlier = locate(old, tag);
        if (earlier >= 0 && old->rows[earlier].key != key) return 0;
        order->rows[order->count++] = (EditorIdentity){key, tag};
    }
    return 1;
}

static int decode_box(EditorBox *box, const uint8_t *p, uint32_t size) {
    if (size != 64 || word(p+12) || box->changed) return 0;
    *box = (EditorBox){number(p+16), number(p+24), number(p+32), number(p+40),
                      number(p+48), number(p+56), 1};
    return box->width > 0 && box->height > 0 && isfinite(box->x + box->width) &&
        isfinite(box->y + box->height) && box->content_width >= 0 &&
        box->content_height >= 0 && isfinite(box->content_width) && isfinite(box->content_height);
}

static int decode_value(EditorChange *change, const uint8_t *p, uint32_t size) {
    if (size < 40 || change->has_value) return 0;
    uint32_t units = word(p+12);
    if (units > EDITOR_UNITS || size != ((47 + 2 * units) & ~7u)) return 0;
    EditorValue *v = &change->value;
    v->version = (int32_t)word(p+16);
    v->start = (int32_t)word(p+20);
    v->end = (int32_t)word(p+24);
    v->marked_start = (int32_t)word(p+28);
    v->marked_end = (int32_t)word(p+32);
    v->focused = (int32_t)word(p+36);
    v->units = (int32_t)units;
    for (uint32_t i = 0; i < units; ++i)
        v->text[i] = (uint16_t)(p[40 + i*2] | p[41 + i*2] << 8);
    for (uint32_t i = 40 + 2 * units; i < size; ++i)
        if (p[i]) return 0;
    change->has_value = 1;
    return editor_valid(v);
}

static int decode_navigation(const EditorNavigation *old, EditorNavigation *next,
                             const uint8_t *p, uint32_t size) {
    if (size < 32) return 0;
    *next = *old;
    next->changed = 1;
    next->page = (int32_t)word(p+8);
    next->drawer = (int32_t)word(p+28);
    if (next->drawer && (next->page <= 0 || next->drawer <= next->page)) return 0;
    next->transaction = (int32_t)word(p+12);
    next->progress = number(p+16);
    if (next->transaction < 0 || !(next->progress >= 0 && next->progress <= 1) ||
        (!next->transaction && next->progress)) return 0;
    if (old->page) {
        if (size != 32 || word(p+24) != UINT32_MAX) return 0;
        if (next->page)
            return next->page == old->page && (old->drawer == next->drawer ||
                (!next->transaction && (!old->drawer || !next->drawer)));
        if (old->drawer) return 0;
        next->units = 0;
        return next->transaction > 0 && !next->progress;
    }
    uint32_t units = word(p+24);
    if (next->page <= 0 || next->transaction || units > EDITOR_UNITS ||
        size != ((39 + 2 * units) & ~7u)) return 0;
    EditorValue excerpt = {.units = (int32_t)units, .marked_start = -1, .marked_end = -1};
    for (uint32_t i = 0; i < units; ++i)
        excerpt.text[i] = (uint16_t)(p[32 + 2*i] | p[33 + 2*i] << 8);
    for (uint32_t i = 32 + 2*units; i < size; ++i)
        if (p[i]) return 0;
    if (!editor_valid(&excerpt)) return 0;
    next->units = excerpt.units;
    memcpy(next->text, excerpt.text, 2*units);
    return 1;
}

int editor_decode(const BasisHost *host, const uint8_t *p, int32_t length, EditorBatch *out) {
    if (!host || !p || !out || !host->generation || host->generation > INT32_MAX ||
        host->base >= INT32_MAX || length < 32 || word(p) != 0x46534142 || word(p+4) != 2 ||
        word(p+8) != (uint32_t)length || word(p+12) != host->generation ||
        word(p+16) != host->base + 1 || word(p+20) != host->base || word(p+28) != 32) return 0;
    uint32_t count = word(p+24);
    if (!count || count > 2 * EDITOR_ROWS + 6) return 0;
    memset(out, 0, sizeof *out);
    out->order = host->editors;
    int wrote = 0;
    p += 32;
    uint32_t remaining = (uint32_t)length - 32;
    for (uint32_t i = 0; i < count; ++i) {
        if (remaining < 8) return 0;
        uint32_t size = word(p+4);
        if (size < 8 || size % 8 || size > remaining) return 0;
        int32_t tag = size >= 16 ? (int32_t)word(p+8) : -1;
        int index = locate(&out->order, tag);
        switch ((EditorCommand)word(p)) {
        case EDITOR_ORDER:
            if (i || !decode_order(&out->order, &host->editors, p, size)) return 0;
            out->reordered = 1;
            break;
        case EDITOR_BOX:
            if (wrote || (tag && index < 0) ||
                !decode_box(tag ? &out->changes[index].box : &out->column, p, size)) return 0;
            break;
        case EDITOR_TOOLBAR: {
            if (i != (uint32_t)out->reordered || size < 16 || word(p+12)) return 0;
            EditorToolbar *bar = &out->toolbar;
            bar->changed = 1;
            if (!tag) {
                if (size != 16 || !host->toolbar) return 0;
                break;
            }
            if ((size != 56 && size != 64) || (tag & ~14) != TOOLBAR_PRESENT ||
                (host->base && (!host->toolbar || host->rich_title != (size == 64)))) return 0;
            if (size == 64) {
                bar->paragraph = (int32_t)word(p+56);
                bar->permille = (int32_t)word(p+60);
                if (bar->paragraph <= 0 || bar->permille < 500 || bar->permille > 4000) return 0;
            }
            bar->flags = tag;
            bar->x = number(p+16);
            bar->y = number(p+24);
            bar->split = number(p+32);
            bar->right = number(p+40);
            bar->bottom = number(p+48);
            if (!(bar->x >= 0 && bar->y >= 0 && bar->split > bar->x && bar->right > bar->split &&
                  bar->bottom > bar->y && isfinite(bar->right) && isfinite(bar->bottom))) return 0;
            break;
        }
        case EDITOR_ILLUSTRATION: {
            if (i != (uint32_t)(out->reordered + out->toolbar.changed) || size < 16) return 0;
            EditorPicture *image = &out->picture;
            image->changed = 1;
            if (size == 16) {
                if (tag || word(p+12) || !host->picture.width) return 0;
                break;
            }
            if (size != 40 || tag < 0 || word(p+12) > INT32_MAX) return 0;
            image->tag = tag;
            image->token = (int32_t)word(p+12);
            image->y = number(p+16);
            image->width = number(p+24);
            image->height = number(p+32);
            if (!(image->y >= 0 && image->width > 0 && image->height > 0 &&
                  isfinite(image->width) && isfinite(image->y + image->height))) return 0;
            break;
        }
        case EDITOR_NAVIGATION:
            if (i != (uint32_t)(out->reordered + out->toolbar.changed + out->picture.changed) ||
                !(out->toolbar.changed ? out->toolbar.paragraph : host->rich_title) ||
                !decode_navigation(&host->navigation, &out->navigation, p, size)) return 0;
            break;
        case EDITOR_WINDOW:
            if (size != 24 || i + 1 != count || (host->base && !host->windowed) ||
                word(p+8) != host->sequence || word(p+12)) return 0;
            out->offset = number(p+16);
            if (out->offset < 0 || !isfinite(out->offset)) return 0;
            out->offset_sequence = word(p+8);
            out->correct_offset = 1;
            break;
        case EDITOR_VALUE:
            if (index < 0 || !decode_value(&out->changes[index], p, size)) return 0;
            wrote = 1;
            break;
        default: return 0;
        }
        out->command_mask |= 1u << word(p);
        p += size;
        remaining -= size;
    }
    const EditorPicture *picture = out->picture.changed ? &out->picture : &host->picture;
    if (picture->width) {
        int tag = 0;
        for (int i = 0; i < out->order.count; ++i)
            if (out->order.rows[i].key == 1) tag = out->order.rows[i].tag;
        if (tag != picture->tag || !(out->toolbar.changed ? out->toolbar.paragraph : host->rich_title)) return 0;
    }
    if (out->toolbar.flags && !host->windowed && !out->correct_offset) return 0;
    if (remaining || (!host->base && (!out->reordered || !out->column.changed))) return 0;
    for (int i = 0; i < out->order.count; ++i) {
        if (locate(&host->editors, out->order.rows[i].tag) < 0 &&
            (!out->changes[i].box.changed || !out->changes[i].has_value)) return 0;
    }
    return 1;
}
