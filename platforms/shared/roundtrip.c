#include "basis.h"
#include <assert.h>
#include <stdio.h>

// A portable digit font for protocol checks. UIKit tests use real CoreText.
typedef struct {
    int32_t measured, retired, shown, applied;
    struct { uint16_t glyph; int live; } pool[32];
} Witness;

static BasisShape measure(void *context, const uint16_t *text, int32_t length, double size) {
    Witness *w = context;
    assert(length == 1 && size == 36 && text[0] == (w->applied ? '1' : '0'));
    int32_t id = ++w->measured;
    assert(id < 32);
    w->pool[id].glyph = text[0];
    w->pool[id].live = 1;
    return (BasisShape){id, size * (text[0] == '0' ? .6 : .4), size, size * .8};
}

static void retire(void *context, int32_t id) {
    Witness *w = context;
    assert(id > 0 && id <= w->measured && w->pool[id].live);
    w->pool[id].live = 0;
    w->retired++;
    // The view still has its own hold until an accepted replacement or close.
    if (id == w->shown) assert(w->pool[id].glyph == (w->applied == 1 ? '0' : '1'));
}

static int apply(void *context, const BasisBatch *batch) {
    Witness *w = context;
    assert(batch->changed == (w->applied ? 1u << BASIS_LABEL : 14u));
    BasisView label = batch->views[BASIS_LABEL];
    assert(label.paragraph > 0 && label.paragraph <= w->measured && w->pool[label.paragraph].live);
    if (!w->applied) {
        assert(batch->views[BASIS_COLUMN].width == 320 && batch->views[BASIS_COLUMN].height == 480);
        assert(batch->views[BASIS_BUTTON].width == 160 && batch->views[BASIS_BUTTON].height == 56);
    } else {
        assert(w->shown && !w->pool[w->shown].live && w->pool[w->shown].glyph == '0');
    }
    assert(fabs(label.width - 36 * (w->applied ? .4 : .6)) <= .5);
    w->shown = label.paragraph;
    w->applied++;
    return 1;
}

int main(void) {
    Witness w = {0};
    BasisHost host = {.context = &w, .measure = measure, .release = retire, .apply = apply};
    assert(basis_open(&host, 320, 480, 2));
    assert(basis_tick(&host) && host.base == 1 && w.pool[w.shown].glyph == '0');
    assert(basis_tick(&host) && host.base == 1);
    moonbit_bytes_t invalid = moonbit_make_bytes(32, 0);
    assert(!basis_enqueue(invalid, 31));
    assert(Moonbit_rc_count(Moonbit_object_header(invalid)) == 1);
    moonbit_decref(invalid);
    assert(basis_press(&host) && host.sequence == 1 && w.applied == 1);
    assert(basis_tick(&host) && host.base == 2 && w.pool[w.shown].glyph == '1');
    assert(basis_close(&host) && w.retired == w.measured && w.applied == 2);
    w.shown = 0;
    printf("C11 0 -> 1, events=%u commits=%d measured=%d retired=%d clean=1\n",
           host.sequence, w.applied, w.measured, w.retired);
}
