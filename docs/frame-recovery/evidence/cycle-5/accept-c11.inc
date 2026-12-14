#include "basis.h"
#include <assert.h>
#include <stdio.h>
static int measured, retired, calls;
static double width;
static BasisShape metric(void *ctx, const uint16_t *s, int32_t n, double size) {
    (void)ctx;
    return (BasisShape){ ++measured, n == 1 && s[0] == 0x200b ? width : 21.0, size, size * .8 };
}
static void end(void *ctx, int32_t id) {
    (void)ctx; assert(id > 0); ++retired;
}
static int apply(void *ctx, const BasisBatch *batch) {
    (void)ctx; (void)batch;
    return ++calls != 2;
}
int main(void) {
    double widths[] = {0., .125, 1.};
    int errors=0;
    for (int i=0; i<3; i++) {
        width=widths[i];
        measured=retired=calls=0;
        BasisHost h={.measure=metric, .release=end, .apply=apply};
        assert(basis_open(&h, 320, 480, 2) && basis_tick(&h));
        assert(basis_press(&h) && basis_send(&h, BASIS_TINT, NULL, 0) && !basis_tick(&h));
        assert(calls == 2 && h.base==1);
        uint16_t text=0x200b;
        assert(basis_send(&h, BASIS_CAPTION, &text, 1));
        int first=basis_tick(&h);
        int again=basis_tick(&h);
        printf("width=%g first=%d again=%d sequence=%u base=%u apply_calls=%d\n", width, first, again, h.sequence, h.base, calls);
        if (!first || !again || h.base != 2 || calls != 3) errors++;
        assert(basis_close(&h) && retired == measured);
    }
    return errors;
}
