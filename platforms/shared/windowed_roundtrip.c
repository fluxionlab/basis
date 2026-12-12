// Exercise the installable root, with no test-only MoonBit exports.
#include "basis.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static BasisShape no_measure(void *context, const uint16_t *text, int32_t units, double size) {
    (void)context; (void)text; (void)units; (void)size;
    abort();
}

static void no_release(void *context, int32_t id) {
    (void)context; (void)id;
    abort();
}

static int apply(void *context, const EditorBatch *batch) {
    BasisHost *host = context;
    assert(host->base < 3 && batch->reordered && batch->order.count == 4);
    assert(batch->correct_offset == (host->base == 0));
    if (!host->base) {
        assert(batch->column.changed && batch->column.content_height == 482500);
        assert(batch->offset == 0);
    }
    for (int i = 0; i < batch->order.count; ++i) {
        int key = (host->base == 1 ? 9997 : 1) + i;
        assert(batch->order.rows[i].key == key);
        const EditorChange *change = batch->changes + i;
        assert(change->box.changed && change->box.height == (key % 2 ? 48 : 48.5));
        char expected[32];
        int edited = host->base == 2 && key == 1;
        int length = edited ? snprintf(expected, sizeof expected, "new")
                            : snprintf(expected, sizeof expected, "Row %d", key);
        assert(change->has_value && change->value.units == length);
        assert(change->value.version == edited);
        for (int j = 0; j < length; ++j) assert(change->value.text[j] == expected[j]);
    }
    return 1;
}

int main(void) {
    BasisHost host = {.context = &host, .measure = no_measure, .release = no_release, .apply_editors = apply};
    assert(basis_open(&host, 320, 120, 2) && basis_tick(&host));
    assert(host.windowed && host.base == 1);
    int32_t first = host.editors.rows[0].tag;
    EditorValue edit = {1, 3, 3, -1, -1, 0, 3, {'n', 'e', 'w'}};
    assert(editor_send(&host, host.generation, first, EDITOR_SNAPSHOT, &edit, 0));
    assert(editor_scroll(&host, host.generation, 482380) && basis_tick(&host));
    assert(host.base == 2 && basis_stat(host.instance, EDITOR_FIRST) == 9998);
    edit.version++;
    assert(!editor_send(&host, host.generation, first, EDITOR_SNAPSHOT, &edit, 0));
    assert(editor_scroll(&host, host.generation, 0) && basis_tick(&host));
    assert(host.base == 3 && host.editors.rows[0].tag != first);
    assert(basis_stat(host.instance, EDITOR_INDEXED) == 10000);
    assert(basis_stat(host.instance, EDITOR_PEAK_ROWS) == 4);
    int32_t instance = host.instance;
    assert(basis_close(&host) && basis_stat(instance, BASIS_SCOPES) == -1);
    puts("Standalone windowed rows=10000 first=1,9998,1 peak=4 edits=1 clean=1");
}
