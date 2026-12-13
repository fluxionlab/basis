#include "basis.h"
#include "wire.h"
#include "canvas_journey.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
    BasisHost host;
    int step, reject, calls, offset, measured;
    CanvasRect view;
    uint32_t *pixels;
    uint8_t initial[520];
} Screen;

static BasisShape measure(void *ctx, const uint16_t *text, int32_t length, double size) {
    (void)text; (void)length; (void)size;
    ((Screen *)ctx)->measured++;
    return (BasisShape){0};
}

static void release(void *ctx, int32_t id) {
    (void)ctx; (void)id;
    abort();
}

static int contains(CanvasRect r, double x, double y) {
    return x >= r.x && y >= r.y && x < r.x+r.width && y < r.y+r.height;
}

static int apply(void *ctx, const CanvasBatch *b) {
    Screen *s = ctx;
    if (s->reject) return 0;
    assert(b->content_height == 640 && b->content_width == 320);
    assert(b->tag == CANVAS_CHART && b->scale == 1);
    s->view = b->frame;
    if (!s->pixels) s->pixels = calloc(256*160, sizeof *s->pixels);
    assert(s->pixels);
    for (int y = 0; y < 160; ++y) for (int x = 0; x < 256; ++x) {
        int dirty = 0;
        for (int d = 0; d < b->damage_count; ++d)
            dirty |= contains(b->damage[d], x+.5, y+.5);
        if (!dirty) continue;
        uint32_t *pixel = s->pixels + 256*y+x;
        *pixel = 0;
        for (int f = 0; f < b->fill_count; ++f)
            if (contains(b->fills[f].rect, x+.5, y+.5)) *pixel = b->fills[f].rgba;
    }
    return 1;
}

static int submit(void *ctx, const uint8_t *bytes, int32_t length) {
    Screen *s = ctx;
    assert(++s->calls == 1 && length % 8 == 0);
    if (!s->step) {
        assert(length == sizeof s->initial);
        memcpy(s->initial, bytes, sizeof s->initial);
    }
    printf("CanvasE1 packet %d ", s->step);
    for (int i = 0; i < length; i += 4) printf("%s%d", i ? "," : "", (int32_t)word(bytes+i));
    puts("");
    return basis_commit(ctx, bytes, length);
}

// Full cold redraw of this fixed scene with independently specified colors.
static int verify(const Screen *s) {
    int top = 0;
    while (top < 160 && s->pixels[top*256+64] != 0x1768eaff) ++top;
    assert(top < 160);
    for (int y = 0; y < 160; ++y) for (int x = 0; x < 256; ++x) {
        uint32_t expected = 0xeaf1faff;
        if (x >= 62 && x < 66 && y >= 8 && y < 152) expected = 0x93abc9ff;
        if (x >= 52 && x < 76 && y >= top && y < top+24) expected = 0x1768eaff;
        assert(s->pixels[y*256+x] == expected);
    }
    return top+12;
}

static void invalid(Screen *s) {
    CanvasBatch out;
    BasisHost baseline = {.generation = 1};
    uint8_t packet[520];
    int faults = 0, rejected = 0;
    assert(canvas_decode(&baseline, s->initial, sizeof packet, &out));
    for (size_t i = 0; i < sizeof canvas_faults / sizeof *canvas_faults; ++i) {
        memcpy(packet, s->initial, sizeof packet);
        packet[canvas_faults[i][0]] = (uint8_t)canvas_faults[i][1];
        assert(!canvas_decode(&baseline, packet, sizeof packet, &out));
        faults++;
    }
    for (int opcode = 0; opcode <= 18; ++opcode) {
        if (opcode == 1 || opcode == 2 || opcode == 9) continue;
        memcpy(packet, s->initial, sizeof packet);
        packet[152] = (uint8_t)opcode;
        assert(!canvas_decode(&baseline, packet, sizeof packet, &out));
        rejected |= 1 << opcode;
    }
    // A complete, balanced PushClipRect / PopClip list, with no trailing data.
    memcpy(packet, s->initial, 152);
    packet[8] = 200;
    packet[9] = 0;
    packet[36] = packet[112] = 104;
    packet[37] = packet[113] = 0;
    packet[108] = 2;
    memset(packet+152, 0, 48);
    packet[152] = 3;
    packet[156] = 40;
    memcpy(packet+160, packet+120, 32);
    packet[192] = 6;
    packet[196] = 8;
    assert(!canvas_decode(&baseline, packet, 200, &out));
    baseline.base = 1;
    assert(!canvas_decode(&baseline, s->initial, sizeof packet, &out));

    BasisHost *h = &s->host;
    h->submit = NULL;
    assert(basis_open(h, 320, 480, 1) && basis_tick(h));
    uint32_t g = h->generation;
    int bad[] = {
        canvas_input(h, g-1, CANVAS_CHART, 7, CANVAS_DOWN, 64, 80),
        canvas_input(h, g, 2, 7, CANVAS_DOWN, 64, 80),
        canvas_input(h, g, CANVAS_CHART, -1, CANVAS_DOWN, 64, 80),
        canvas_input(h, g, CANVAS_CHART, 7, (CanvasInput)5, 64, 80),
        canvas_input(h, g, CANVAS_CHART, 7, CANVAS_DOWN, NAN, 80),
        canvas_input(h, g, CANVAS_CHART, 7, CANVAS_MOVE, 64, 80),
        canvas_input(h, g, CANVAS_CHART, 7, CANVAS_UP, 64, 80),
        canvas_input(h, g, CANVAS_CHART, 7, CANVAS_CANCEL, 64, 80)
    };
    size_t count = sizeof bad / sizeof *bad;
    for (size_t i = 0; i < count; ++i) assert(bad[i] == -1);
    assert(!h->sequence && basis_stat(h->instance, CANVAS_CALLS) == 0);
    assert(canvas_input(h, g, CANVAS_CHART, 7, CANVAS_DOWN, 64, 80) == 7);
    assert(canvas_input(h, g, CANVAS_CHART, 7, CANVAS_DOWN, 64, 80) == -1);
    assert(basis_close(h));
    free(s->pixels);
    s->pixels = NULL;
    printf("CanvasE1 invalid %d %d %zu clip=1 replay=1 duplicate=1\n", faults, rejected, count);
}

static int touch(BasisHost *h, CanvasInput kind, int y) {
    return canvas_input(h, h->generation, CANVAS_CHART, 7, kind, 64, y);
}

static int positive(void *ctx, const CanvasBatch *b) {
    (void)ctx;
    return b->frame.width * b->scale >= .999999 && b->frame.height * b->scale >= .999999;
}

static void boundaries(void) {
    for (int state = 0; state < 4; ++state) {
        for (int end = CANVAS_UP; end <= CANVAS_CANCEL; ++end) {
            for (int y = 64; y >= 48; y -= 16) {
                Screen s = {.host = {.context = &s, .measure = measure, .release = release,
                                     .apply_canvas = apply}};
                BasisHost *h = &s.host;
                assert(basis_open(h, 320, 480, 1) && basis_tick(h));
                assert(touch(h, CANVAS_DOWN, 80) == 7);
                assert(touch(h, CANVAS_MOVE, 64) == 7 && basis_tick(h));
                assert(touch(h, CANVAS_MOVE, 48) == 7);
                if (state == 0) assert(basis_tick(h));
                if (state >= 2) {
                    s.reject = 1;
                    assert(!basis_tick(h));
                    s.reject = 0;
                    if (state == 3) assert(basis_tick(h));
                }
                assert(touch(h, (CanvasInput)end, 48) == 1);
                int ink = verify(&s) == y;
                int flags = touch(h, CANVAS_DOWN, y);
                assert(flags == (ink ? 7 : 0) && basis_stat(h->instance, CANVAS_VALUE) == 48);
                uint32_t base = h->base;
                assert(basis_tick(h) && verify(&s) == 48);
                assert(basis_stat(h->instance, CANVAS_CAPTURES) == ink);
                assert(touch(h, (CanvasInput)end, y) == ink);
                printf("ChartBounds hit %d %d %d %u %d %u\n", state, end, y, base, flags, h->base);
                assert(basis_close(h));
                free(s.pixels);
            }
        }
    }
    for (int mode = 0; mode < 3; ++mode) {
        for (size_t i = 0; i < sizeof chart_sizes / sizeof *chart_sizes; ++i) {
            const double *size = chart_sizes[i];
            Screen s = {.host = {.context = &s, .measure = measure, .release = release,
                                 .apply_canvas = positive}};
            BasisHost next = s.host, *h = &s.host;
            int accepted;
            if (!mode) accepted = basis_open(h, size[0], size[1], size[2]);
            else {
                assert(basis_open(h, 320, 480, 1) && basis_tick(h));
                assert(touch(h, CANVAS_DOWN, 80) == 7);
                if (mode == 1) accepted = basis_viewport(h, size[0], size[1], size[2]);
                else {
                    accepted = basis_replace(h, &next, size[0], size[1], size[2]);
                    if (accepted) h = &next;
                }
            }
            if (accepted) assert(basis_tick(h) && basis_tick(h));
            else if (mode) {
                assert(basis_tick(h) && touch(h, CANVAS_MOVE, 64) == 7);
                assert(touch(h, CANVAS_UP, 64) == 1 && basis_tick(h));
                assert(basis_stat(h->instance, CANVAS_VALUE) == 64);
            }
            printf("ChartBounds size %d %zu %d %u\n", mode, i, accepted, h->base);
            if (accepted || mode) assert(basis_close(h));
        }
    }
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "--bounds")) {
        boundaries();
        return 0;
    }
    assert(argc == 1);
    Screen s = {.host = {.context = &s, .measure = measure, .release = release,
                         .submit = submit, .apply_canvas = apply}};
    BasisHost *h = &s.host;
    assert(basis_open(h, 320, 480, 1));
    int32_t instance = h->instance;
    for (size_t i = 0; i < sizeof canvas_e1 / sizeof *canvas_e1; ++i) {
        const int *row = canvas_e1[i];
        int kind = row[0], id = row[1], x = row[2], y = row[3], tick = row[4];
        if (kind > 0) {
            int flags = canvas_input(h, h->generation, CANVAS_CHART, id, (CanvasInput)kind, x, y);
            printf("CanvasE1 input %d %d %d %d %d %d %d %d %d\n", s.step, id, kind, x, y, flags,
                   basis_stat(instance, CANVAS_POINTERS), basis_stat(instance, CANVAS_CAPTURES),
                   basis_stat(instance, CANVAS_DOWNS+kind-1));
            assert(flags == (kind <= CANVAS_MOVE ? 7 : 1));
        } else if (kind == -1) s.offset = y;
        if (!tick) continue;
        s.calls = 0;
        s.reject = tick == 2;
        assert(basis_tick(h) == !s.reject);
        int shown = verify(&s);
        printf("CanvasE1 frame %d %d %u %d %d %d %d ", s.step++, s.calls, h->base, shown,
               s.offset, (int)s.view.y+shown-s.offset, s.measured);
        for (int j = 0; j < CANVAS_STAT_COUNT; ++j)
            printf("%s%d", j ? "," : "", basis_stat(instance, j));
        puts("");
    }
    assert(basis_close(h));
    free(s.pixels);
    s.pixels = NULL;
    assert(!h->generation && basis_stat(instance, CANVAS_NODES) == -1);
    assert(canvas_input(h, 1, CANVAS_CHART, 7, CANVAS_DOWN, 64, 48) == -1);
    printf("CanvasE1 exit %d clean=1\n", s.step);
    invalid(&s);
    return 0;
}
