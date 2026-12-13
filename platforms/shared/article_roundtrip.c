// Exercise the ordinary article archive with no replay-only exports.
#include "basis.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static int measured, retired;
static int32_t first;

static BasisShape no_plain(void *context, const uint16_t *text, int32_t units, double size) {
    (void)context; (void)text; (void)units; (void)size;
    abort();
}

static BasisShape measure(void *context, const uint16_t *text, int32_t length, double size,
                          const BasisRun *runs, int32_t count) {
    (void)context;
    const uint16_t expected[] = {'A', 0x4e2d, 0x6587, 0xd83d, 0xde42};
    assert(length == 5 && !memcmp(text, expected, sizeof expected));
    assert(count == 3 && size == 16);
    assert(runs[1].start == 1 && runs[1].end == 3 && runs[1].bold && runs[1].size == 18);
    return (BasisShape){++measured, 64, 24, 16};
}

static void release(void *context, int32_t token) {
    (void)context;
    assert(token > 0 && token <= measured);
    retired++;
}

static int apply(void *context, const EditorBatch *batch) {
    BasisHost *host = context;
    assert(batch->order.count && batch->order.rows[0].key == 1);
    if (!host->base) {
        first = batch->order.rows[0].tag;
        assert(batch->toolbar.paragraph && batch->toolbar.y == 47 && batch->column.y == 95);
        assert(batch->changes[0].has_value && batch->changes[0].value.units == 4);
        assert(batch->changes[0].box.y == 0 && !batch->picture.changed);
    } else {
        int loaded = host->base == 2;
        assert(host->base <= 2 && batch->order.rows[0].tag == first);
        assert(batch->picture.changed && batch->picture.tag == first);
        assert(batch->picture.token == (loaded ? first : 0));
        assert(batch->picture.width == (loaded ? 288 : 80));
        assert(batch->picture.height == (loaded ? 96 : 40));
        assert(batch->changes[0].box.y == batch->picture.height);
        if (loaded) {
            // The first field fits above the IME even though the row does not.
            assert(batch->column.y == 48 && batch->column.height == 118);
            assert(editor_offset_applies(host, batch) && batch->offset == 26);
            EditorBox field = batch->changes[0].box;
            assert(field.y >= batch->offset && field.y + field.height == batch->offset + batch->column.height);
        }
    }
    return 1;
}

int main(void) {
    BasisHost h = {.context = &h, .measure = no_plain, .rich = measure,
                   .release = release, .apply_editors = apply};
    assert(basis_open(&h, 390, 844, 2));
    assert(basis_editor_viewport(&h, 390, 844, 2, 0, 47, 0, 34, 0) && basis_tick(&h));
    assert(h.windowed && h.rich_title && h.base == 1 && first > 0);
    assert(basis_stat(h.instance, EDITOR_INDEXED) == 32);
    assert(editor_picture(&h, h.instance, h.generation, first, EDITOR_REQUEST, first, 0, 0));
    assert(basis_tick(&h) && h.base == 2);
    EditorValue edit = {1, 1, 1, -1, -1, 1, 1, {0x597d}};
    assert(editor_send(&h, h.generation, first, EDITOR_SNAPSHOT, &edit, 0));
    assert(editor_send(&h, h.generation, 0, EDITOR_ACTIVATE, NULL, 0));
    assert(basis_editor_viewport(&h, 844, 390, 2, 47, 0, 47, 21, 224));
    assert(editor_picture(&h, h.instance, h.generation, first, EDITOR_DECODED, first, 288, 96));
    assert(!editor_picture(&h, h.instance, h.generation, first, EDITOR_DECODED, first, 0, 0));
    assert(basis_tick(&h) && basis_tick(&h) && h.base == 3);
    assert(basis_stat(h.instance, EDITOR_ROW + EDITOR_TEXT) == 0x597d);
    assert(basis_stat(h.instance, EDITOR_ACTIONS) == 1);
    assert(basis_stat(h.instance, BASIS_BUILDS) == 1);
    assert(basis_close(&h) && measured && retired == measured);
    puts("Standalone article rows=32 image=288x96 edits=1 actions=1 clean=1");
}
