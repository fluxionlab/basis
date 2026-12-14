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
    uint32_t *pixels, *board;
    int e2, run, scale, presentations, charts;
    uint8_t initial[928];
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

static uint32_t over(uint32_t src, uint32_t dst) {
    uint32_t a = src & 255, out = a + ((dst & 255) * (255-a) + 127)/255;
    for (int k = 8; k <= 24; k += 8)
        out |= ((((src >> k) & 255)*a + ((dst >> k) & 255)*(255-a) + 127)/255) << k;
    return out;
}

static void paint(const CanvasSurface *b, uint32_t *pixels, int scale) {
    for (int y = 0; y < 160*scale; ++y) for (int x = 0; x < 256*scale; ++x) {
        int dirty = 0;
        for (int d = 0; d < b->damage_count; ++d)
            dirty |= contains(b->damage[d], (x+.5)/scale, (y+.5)/scale);
        if (!dirty) continue;
        uint32_t *pixel = pixels + 256*scale*y+x;
        *pixel = 0;
        for (int f = 0; f < b->fill_count; ++f)
            if (contains(b->fills[f].rect, (x+.5)/scale, (y+.5)/scale))
                *pixel = over(b->fills[f].rgba,*pixel);
    }
}

static int apply(void *ctx, const CanvasBatch *batch) {
    Screen *s = ctx;
    if (s->reject) return 0;
    if (batch->board_only) {
        free(s->pixels);
        s->pixels = NULL;
    }
    int scale = s->e2 && s->step >= 6 ? 2 : 1;
    size_t n = 256*160*scale*scale;
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        int board = b->tag == CANVAS_BOARD;
        assert(b->content_height == 640 && b->content_width == 320 && b->scale == scale);
        assert(b->frame.y == (board ? 304 : 48) && b->frame.x == 32);
        uint32_t **image = board ? &s->board : &s->pixels;
        if (!*image || s->scale != scale) {
            free(*image);
            *image = calloc(n, sizeof **image);
            assert(*image && b->damage_count == 1 && b->damage[0].width == 256);
        }
        if (board) ++s->presentations;
        else { ++s->charts; s->view = b->frame; }
        if (board && s->e2 && s->step == 4) {
            CanvasSurface split = *b;
            split.damage_count = 2;
            split.damage[0] = (CanvasRect){40,48,48,48};
            split.damage[1] = (CanvasRect){48,48,48,48};
            uint32_t *copy = malloc(n * sizeof *copy);
            assert(copy);
            memcpy(copy, *image, n * sizeof *copy);
            paint(&split, copy, scale);
            paint(b, *image, scale);
            assert(!memcmp(copy, *image, n * sizeof *copy));
            free(copy);
        } else paint(b, *image, scale);
    }
    s->scale = scale;
    return 1;
}

static int submit(void *ctx, const uint8_t *bytes, int32_t length) {
    Screen *s = ctx;
    assert(++s->calls == 1 && length % 8 == 0);
    if (!s->step) {
        assert(length == sizeof s->initial);
        memcpy(s->initial, bytes, sizeof s->initial);
    }
    if (s->run) printf("CanvasE3 packet %d %d ", s->run, s->step);
    else printf("CanvasE%d packet %d ", s->e2 ? 2 : 1, s->step);
    // Each process may already have opened another host. Normalize only
    // its independently verified generation before comparing transcripts.
    assert(word(bytes+12) == s->host.generation);
    for (int i = 0; i < length; i += 4) printf("%s%d", i ? "," : "", i == 12 ? 1 : (int32_t)word(bytes+i));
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
        if (((x >= 62 && x < 66) || (x >= 190 && x < 194)) && y >= 8 && y < 152) expected = 0x93abc9ff;
        if (x >= 52 && x < 76 && y >= top && y < top+24) expected = 0x1768eaff;
        if (x >= 180 && x < 204 && y >= 68 && y < 92) expected = 0x1768eaff;
        assert(s->pixels[y*256+x] == expected);
    }
    return top+12;
}

static void invalid(Screen *s) {
    CanvasBatch out;
    BasisHost baseline = {.generation = 1};
    uint8_t packet[928];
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
    memcpy(packet+200, s->initial+808, 120);
    packet[8] = 64;
    packet[9] = 1;
    packet[36] = packet[112] = 104;
    packet[37] = packet[113] = 0;
    packet[108] = 2;
    memset(packet+152, 0, 48);
    packet[152] = 3;
    packet[156] = 40;
    memcpy(packet+160, packet+120, 32);
    packet[192] = 6;
    packet[196] = 8;
    assert(!canvas_decode(&baseline, packet, 320, &out));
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
        canvas_input(h, g, CANVAS_CHART, 7, CANVAS_CANCEL, 64, 80),
        canvas_input(h, g, CANVAS_BOARD, 0, (CanvasInput)10, 0, 0),
        canvas_input(h, g, CANVAS_BOARD, 1, CANVAS_RED, 0, 0),
        canvas_input(h, g, CANVAS_BOARD, 0, CANVAS_LOST, 0, 1),
        canvas_input(h, g, CANVAS_BOARD, 7, CANVAS_UP, 0, 1),
        canvas_input(h, g, CANVAS_CHART, 0, CANVAS_GREY, 0, 0)
    };
    size_t count = sizeof bad / sizeof *bad;
    for (size_t i = 0; i < count; ++i) assert(bad[i] == -1);
    assert(!h->sequence && basis_stat(h->instance, CANVAS_CALLS) == 0);
    assert(canvas_input(h, g, CANVAS_CHART, 7, CANVAS_DOWN, 64, 80) == 7);
    assert(canvas_input(h, g, CANVAS_CHART, 7, CANVAS_DOWN, 64, 80) == -1);
    assert(basis_close(h));
    free(s->pixels); free(s->board);
    s->pixels = s->board = NULL;
    printf("CanvasE1 invalid %d %d %zu clip=1 replay=1 duplicate=1\n", faults, rejected, count);
}

static int touch(BasisHost *h, CanvasInput kind, int y) {
    return canvas_input(h, h->generation, CANVAS_CHART, 7, kind, 64, y);
}

static int positive(void *ctx, const CanvasBatch *batch) {
    (void)ctx;
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        if (b->frame.width * b->scale < .999999 || b->frame.height * b->scale < .999999) return 0;
    }
    return 1;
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
                free(s.pixels); free(s.board);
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

static void verify_pair(const Screen *s) {
    int k = s->step, scale = s->scale;
    int red = k >= 4 && k < 9 ? 48 : 40, blue = k >= 5 ? 176 : 64;
    for (int i = 0; i < 256*160*scale*scale; ++i) {
        int x = i/scale%256, y = i/(256*scale*scale);
        uint32_t chart = 0xeaf1faff, board = 0;
        if (((x >= 62 && x < 66) || (x >= 190 && x < 194)) && y >= 8 && y < 152) chart = 0x93abc9ff;
        if (x >= 52 && x < 76 && y >= 68 && y < 92) chart = 0x1768eaff;
        if (x >= 180 && x < 204 && y >= 68 && y < 92) chart = 0x1768eaff;
        if (k >= 1 && k <= 9 && x >= 8 && x < 248 && y >= 16 && y < 144) board = 0x808080ff;
        if (x >= red && x < red+48 && y >= 48 && y < 96) {
            if (k >= 2 && k <= 8) board = 0xc04040ff;
            if (k == 12) board = 0x80000080;
        }
        if (k >= 3 && k <= 7 && x >= blue && x < blue+48 && y >= 64 && y < 112)
            board = board == 0xc04040ff ? 0x6020a0ff : 0x4040c0ff;
        assert(s->board[i] == board && s->pixels[i] == chart);
    }
}

static void board_journey(void) {
    Screen s = {.host = {.context = &s, .measure = measure, .release = release,
                         .submit = submit, .apply_canvas = apply}, .e2 = 1};
    BasisHost *h = &s.host;
    assert(basis_open(h, 320, 480, 1));
    int32_t instance = h->instance;
    for (size_t i = 0; i < sizeof canvas_e2 / sizeof *canvas_e2; ++i) {
        const int *row = canvas_e2[i];
        int kind = row[0], id = row[1], x = row[2], y = row[3];
        if (kind == -2) assert(basis_viewport(h, 320, 480, 2));
        else if (kind > 0) {
            if (kind == CANVAS_LOST) { free(s.board); s.board = NULL; }
            int flags = canvas_input(h,h->generation,CANVAS_BOARD,id,(CanvasInput)kind,x,y);
            printf("CanvasE2 input %d %d %d %d %d %d %d %d\n",s.step,id,kind,x,y,flags,
                   basis_stat(instance,CANVAS_POINTERS),basis_stat(instance,CANVAS_CAPTURES));
            assert(flags == (kind <= CANVAS_MOVE ? 7 : 1));
        }
        if (!row[4]) continue;
        s.calls = 0;
        assert(basis_tick(h) && s.scale == (s.step < 6 ? 1 : 2));
        assert(s.presentations == (int)h->base && s.charts == (s.step < 6 ? 1 : 2));
        verify_pair(&s);
        printf("CanvasE2 frame %d %d %u %d ",s.step++,s.calls,h->base,s.measured);
        for (int j = 0; j < CANVAS_Q; ++j)
            printf("%s%d",j ? "," : "",basis_stat(instance,j));
        printf(" %d\n",256*160*s.scale*s.scale);
    }
    assert(basis_close(h));
    free(s.pixels); free(s.board);
    assert(!h->generation && basis_stat(instance,CANVAS_NODES) == -1);
    printf("CanvasE2 exit %d clean=1\n",s.step);
}

static void interaction(int run) {
    Screen s = {.host = {.context = &s, .measure = measure, .release = release,
                         .submit = submit, .apply_canvas = apply}, .run = run};
    BasisHost *h = &s.host;
    assert(basis_open(h,320,480,1));
    int instance = h->instance, active = 0;
    for (size_t i = 0; i < sizeof canvas_e3 / sizeof *canvas_e3; ++i) {
        const int *r = canvas_e3[i];
        int code = r[0], id = r[1];
        if (code < 0 && code != -32) active = code == -run;
        if (!active) continue;
        if (code == -32) s.offset = r[3];
        if (code > 0) {
            int flags = canvas_input(h,h->generation,code >= 100 ? CANVAS_BOARD : CANVAS_CHART,
                                     id,(CanvasInput)(code%100),r[2],r[3]);
            printf("CanvasE3 input %d %d %d %d %d %d %d %d %d %d %d %d\n",run,s.step,code,id,flags,
                   basis_stat(instance,CANVAS_POINTERS),basis_stat(instance,CANVAS_CAPTURES),
                   basis_stat(instance,CANVAS_CALLS),basis_stat(instance,CANVAS_STOPS),
                   basis_stat(instance,CANVAS_UPS),basis_stat(instance,CANVAS_CANCELS),
                   basis_stat(instance,CANVAS_LEAVES));
        }
        if (!r[4]) continue;
        s.calls = 0;
        assert(basis_tick(h) && !s.measured && s.board);
        assert((s.pixels == NULL) == (run == 4 && s.step >= 4));
        int p = basis_stat(instance,CANVAS_VALUE), q = basis_stat(instance,CANVAS_Q);
        int red = basis_stat(instance,CANVAS_RED_X);
        for (int j = 0; j < 256*160; ++j) {
            int x = j%256, y = j/256, center = x >= 128 ? q : p;
            x %= 128;
            uint32_t ink = 0xeaf1faff;
            if (x >= 62 && x < 66 && y >= 8 && y < 152) ink = 0x93abc9ff;
            if (x >= 52 && x < 76 && y >= center-12 && y < center+12) ink = 0x1768eaff;
            if (s.pixels) assert(s.pixels[j] == ink);
            int inside_red = red >= 0 && j%256 >= red && j%256 < red+48 && y >= 48 && y < 96;
            assert(s.board[j] == (inside_red ? 0x80000080 : 0u));
        }
        printf("CanvasE3 frame %d %d %d %u %d ",run,s.step++,s.calls,h->base,s.offset);
        for (int j = 0; j < CANVAS_STAT_COUNT; ++j)
            printf("%s%d",j ? "," : "",basis_stat(instance,j));
        puts("");
    }
    if (run == 4) {
        assert(canvas_input(h,h->generation,CANVAS_BOARD,0,CANVAS_RED,0,0) == 1);
        s.calls = 0;
        s.run = 0;
        h->submit = NULL;
        assert(basis_tick(h) && !s.pixels && s.board[64*256+56] == 0x80000080);
        assert(canvas_input(h,h->generation,CANVAS_BOARD,7,CANVAS_DOWN,56,64) == 7);
    }
    assert(basis_close(h) && !h->generation && basis_stat(instance,CANVAS_NODES) == -1);
    free(s.pixels);
    free(s.board);
    printf("CanvasE3 exit %d %d clean=1\n",run,s.step);
}

#include "canvas_caption_test.h"

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "--bounds")) {
        boundaries();
        caption_resize_boundaries();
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
        for (int j = 0; j < CANVAS_Q; ++j)
            printf("%s%d", j ? "," : "", basis_stat(instance, j));
        puts("");
    }
    assert(basis_close(h));
    free(s.pixels); free(s.board);
    s.pixels = s.board = NULL;
    assert(!h->generation && basis_stat(instance, CANVAS_NODES) == -1);
    assert(canvas_input(h, 1, CANVAS_CHART, 7, CANVAS_DOWN, 64, 48) == -1);
    printf("CanvasE1 exit %d clean=1\n", s.step);
    invalid(&s);
    board_journey();
    for (int run = 1; run <= 6; ++run) interaction(run);
    shared_journey();
    shared_boundaries();
    recovery(0,canvas_e4b,sizeof canvas_e4b/sizeof *canvas_e4b);
    for (int run=1;run<=3;++run) recovery(run,canvas_e4c,sizeof canvas_e4c/sizeof *canvas_e4c);
    return 0;
}
