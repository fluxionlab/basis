// From the repository root after the ordinary archive is built
// clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared platforms/shared/{basis,editor}.c docs/adaptive-content/evidence/cycle-11/accept11-focus.c _build/hosts/article/button_native.a -lm -o _build/accept11-focus
#include "basis.h"
#include <assert.h>
#include <stdio.h>
static int measured, retired, tag, second, key;
static EditorBox field, viewport;
static double offset;
static BasisShape unused(void *ctx, const uint16_t *text, int32_t length, double size) {
    (void)ctx; (void)text; (void)length; (void)size;
    assert(0);
}
static BasisShape measure(void *ctx, const uint16_t *text, int32_t length, double size, const BasisRun *runs, int32_t count) {
    (void)ctx; (void)text; (void)runs;
    assert(count == 3 && length == 5);
    return (BasisShape){++measured, 4*size, 1.5*size, size};
}
static void release(void *ctx, int32_t token) {
    (void)ctx;
    assert(token > 0 && token <= measured);
    retired++;
}
static int apply(void *ctx, const EditorBatch *batch) {
    assert(batch->order.count && batch->order.rows[0].key == 1);
    if (!tag) tag = batch->order.rows[0].tag;
    assert(batch->order.rows[0].tag == tag);
    assert(batch->order.count > 1 && batch->order.rows[1].key == 2);
    if (!second) second = batch->order.rows[1].tag;
    assert(batch->order.rows[1].tag == second);
    if (batch->column.changed) viewport = batch->column;
    if (batch->changes[key-1].box.changed) field = batch->changes[key-1].box;
    if (editor_offset_applies(ctx, batch)) offset = batch->offset;
    return 1;
}
static int run(int kb, int permille, int late) {
    tag = 0; second = 0; offset = 0;
    BasisHost h = {.context = &h, .measure = unused, .rich = measure, .release = release, .apply_editors = apply};
    assert(basis_open(&h, 390, 844, 2));
    assert(basis_editor_viewport(&h, 390, 844, 2, 0, 47, 0, 34, 0) && basis_tick(&h));
    assert(editor_picture(&h, h.instance, h.generation, tag, EDITOR_REQUEST, tag, 0, 0) && basis_tick(&h));
    if (!late) assert(editor_picture(&h, h.instance, h.generation, tag, EDITOR_DECODED, tag, 288, 96) && basis_tick(&h));
    EditorValue edit = {1, 5, 5, -1, -1, 1, 5, {0x884c, '0'+key, 0xb7, '5', 0x597d}};
    assert(editor_send(&h, h.generation, key == 1 ? tag : second, EDITOR_SNAPSHOT, &edit, 0));
    assert(editor_send(&h, h.generation, 0, EDITOR_FONTSCALE, NULL, permille) && basis_tick(&h));
    assert(basis_editor_viewport(&h,844,390,2,47,0,47,21,kb) && basis_tick(&h));
    if (late) assert(editor_picture(&h, h.instance, h.generation, tag, EDITOR_DECODED, tag, 288, 96) && basis_tick(&h));
    assert(basis_tick(&h) && basis_stat(h.instance, EDITOR_ROW+(key-1)*EDITOR_STRIDE+EDITOR_FOCUSED) == 1);
    assert(field.height <= viewport.height && viewport.y + viewport.height == 390 - kb);
    double top = viewport.y + field.y - offset;
    double bottom = top + field.height;
    int visible = top >= viewport.y && bottom <= 390 - kb;
    printf("key=%d kb=%d permille=%d late=%d focus=1 view=%.1f..%.1f offset=%.1f field=%.1f..%.1f visible=%d\n",
           key,kb,permille,late,viewport.y,viewport.y+viewport.height,offset,top,bottom,visible);
    assert(basis_close(&h) && retired == measured);
    return !visible;
}
int main(void) {
    int failures = 0;
    for (int late=0; late<=1; late++) {
        key=2; failures += run(180,1000,late);
        key=1; failures += run(180,1000,late);
        failures += run(180,2000,late);
        failures += run(224,1000,late);
        failures += run(250,1000,late);
    }
    printf("focused bounds failures=%d/10\n", failures);
    return failures != 0;
}
