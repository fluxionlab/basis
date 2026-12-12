#include "basis.h"
#include "journey.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    uint16_t units[64];
    int length, live;
} Paragraph;

typedef struct {
    BasisHost host;
    int measured, retired, shown, applied, tinted, damaged;
    Paragraph pool[16];
    BasisView views[4];
    const int *fault;
} Witness;

// The same portable digit font as the memory host. Platform tests use native text.
static BasisShape measure(void *context, const uint16_t *text, int32_t length, double size) {
    Witness *w = context;
    assert(length > 0 && length <= 64 && size == 36);
    assert(!basis_tick(&w->host) && !basis_press(&w->host) && !basis_close(&w->host));
    int32_t id = ++w->measured;
    assert(id < 16);
    Paragraph *p = &w->pool[id];
    p->live = 1;
    p->length = length;
    memcpy(p->units, text, 2 * (size_t)length);
    double width = 0;
    for (int i = 0; i < length; i++) {
        if (text[i] < 0xdc00 || text[i] > 0xdfff)
            width += size * (text[i] == '1' ? .4 : .6);
    }
    return (BasisShape){id, width, size, size * .8};
}

static void retire(void *context, int32_t id) {
    Witness *w = context;
    assert(id > 0 && id <= w->measured && w->pool[id].live);
    w->pool[id].live = 0;
    w->retired++;
    if (id != w->shown) w->pool[id].length = 0;
}

static int apply(void *context, const BasisBatch *batch) {
    Witness *w = context;
    int id = batch->views[BASIS_LABEL].paragraph;
    if ((batch->changed & (1u << BASIS_LABEL)) &&
        (id <= 0 || id > w->measured || !w->pool[id].live)) return 0;
    assert(!basis_tick(&w->host));
    if (!w->applied) assert(batch->changed == 14);
    else assert(batch->changed == (1u << BASIS_LABEL) ||
                (!batch->changed && batch->ink_changed));
    if (id) {
        if (w->shown) {
            assert(w->pool[w->shown].length && !w->pool[w->shown].live);
            w->pool[w->shown].length = 0;
        }
        w->shown = id;
    }
    for (int slot = 1; slot <= 3; ++slot)
        if (batch->changed & (1u << slot)) w->views[slot] = batch->views[slot];
    if (batch->ink_changed) w->tinted = batch->tinted;
    w->applied++;
    return 1;
}

static void visible(const Witness *w, int value) {
    const Paragraph *p = &w->pool[w->shown];
    char expected[16];
    assert(snprintf(expected, sizeof expected, "%d", value) == p->length);
    for (int i = 0; i < p->length; ++i) assert(p->units[i] == expected[i]);
    BasisView root = w->views[1], label = w->views[2], button = w->views[3];
    assert(!root.x && !root.y && root.width == 320 && root.height == 480);
    assert(button.x == 80 && button.y == 230 && button.width == 160 && button.height == 56);
    double width = value == 1 ? 14.4 : value < 10 ? 21.6 : 36;
    assert(2 * label.x == round(320-width) && 2 * (label.x+label.width) == round(320+width));
    assert(label.y == 194 && label.y+label.height == button.y);
}

static void start(Witness *w) {
    *w = (Witness){.host = {.context = w, .measure = measure, .release = retire, .apply = apply}};
    assert(basis_open(&w->host, 320, 480, 2));
    assert(!basis_press(&w->host));
    assert(basis_tick(&w->host) && w->host.base == 1);
    visible(w, journey[0][BASIS_ROOT]);
}

static void finish(Witness *w) {
    assert(basis_close(&w->host) && w->retired == w->measured);
    assert(!basis_tick(&w->host) && !basis_press(&w->host) && !basis_close(&w->host));
    assert(basis_stat(0) == -1);
    w->pool[w->shown].length = 0;
    w->shown = 0;
    for (int i = 1; i <= w->measured; i++)
        assert(!w->pool[i].length && !w->pool[i].live);
}

static void replay(void) {
    Witness w;
    start(&w);
    for (size_t i = 0; i < ROWS(journey); ++i) {
        const int *step = journey[i];
        switch (step[0]) {
        case 0: break;
        case 1: assert(basis_press(&w.host)); break;
        case 2: assert(basis_send(&w.host, BASIS_TINT, NULL, 0)); break;
        case 3: assert(basis_press(&w.host) && basis_press(&w.host)); break;
        default: assert(0);
        }
        if (i) assert(basis_tick(&w.host));
        visible(&w, step[BASIS_ROOT]);
        int commits = step[4], reads = step[5];
        assert((int)w.host.sequence == step[3] && basis_stat(BASIS_INPUTS) == step[3]);
        assert((int)w.host.base == commits && basis_stat(BASIS_COMMITS) == commits && w.applied == commits);
        assert(w.tinted == (step[6] == 2) && w.measured == reads && w.retired == reads-1);
        assert(basis_stat(BASIS_TEXT_READS) == reads && basis_stat(BASIS_COLOR_READS) == step[6]);
        assert(basis_stat(BASIS_BUILDS) == 1 && basis_stat(BASIS_SOLVES) == reads);
        assert(basis_stat(BASIS_HITS) == reads-1 && basis_stat(BASIS_MISSES) == 1+reads*3);
        assert(basis_stat(BASIS_BOXES) == (BASIS_ROOT == 1 ? reads + 2 : 3));
        assert(basis_stat(BASIS_COMMANDS) == commits+2);
        assert(basis_stat(BASIS_BYTES) == commits*32 + (commits+2)*48);
        assert(basis_stat(BASIS_SCOPES) > 1 && basis_stat(BASIS_EFFECTS) == 2);
        assert(basis_stat(BASIS_EDGES) > 0 && basis_stat(BASIS_NODES) == 3);
        assert(!basis_stat(BASIS_PENDING) && !basis_stat(BASIS_QUEUED));
        printf("root=%d step=%zu value=%d measured=%d retired=%d stats:", BASIS_ROOT, i,
               step[BASIS_ROOT], w.measured, w.retired);
        for (int field = 0; field < BASIS_STAT_COUNT; ++field) printf(" %d", basis_stat(field));
        puts("");
    }
    finish(&w);
}

static void put(uint8_t *p, uint32_t n) {
    for (unsigned i = 0; i < 4; i++) p[i] = (uint8_t)(n >> (8*i));
}

static int damage(uint8_t *p, int n, const int *fault) {
    if (fault[0] == -1) {
        assert(fault[1] >= 0 && fault[1] <= 225);
        return fault[1];
    }
    assert(fault[0] >= 0 && fault[0]+4 <= n);
    put(p+fault[0], (uint32_t)fault[1]);
    return n;
}

static void bad_event(const int *fault) {
    Witness w;
    start(&w);
    uint8_t msg[225] = {0};
    uint32_t fields[] = {0x45534142, 1, 32, w.host.generation, 1, BASIS_BUTTON, BASIS_PRESS, 0};
    for (size_t i = 0; i < ROWS(fields); ++i) put(msg+4*i, fields[i]);
    int len = fault ? damage(msg, 32, fault) : 32;
    moonbit_bytes_t bytes = moonbit_make_bytes_raw(len);
    memcpy(bytes, msg, (size_t)len);
    assert(!basis_enqueue(bytes, fault ? len : len-1));
    assert(Moonbit_rc_count(Moonbit_object_header(bytes)) == 1);
    moonbit_decref(bytes);
    assert(basis_tick(&w.host) && w.host.base == 1 && w.measured == 1 && !basis_stat(BASIS_INPUTS));
    visible(&w, journey[0][BASIS_ROOT]);
    assert(basis_press(&w.host) && basis_tick(&w.host));
    visible(&w, journey[2][BASIS_ROOT]);
    finish(&w);
}

// Exercise the real confirmation callback, substituting a damaged candidate.
static int corrupt(void *context, const uint8_t *bytes, int32_t length) {
    Witness *w = context;
    uint8_t msg[226] = {0};
    assert((length == 80 || length == 128) && !w->damaged);
    memcpy(msg+1, bytes, (size_t)length);
    w->damaged++;
    return basis_commit(context, msg+1, damage(msg+1, length, w->fault));
}

static void bad_frame(const int *fault, BasisEvent action, int mixed) {
    Witness w;
    start(&w);
    w.fault = fault;
    basis_install((BasisCallbacks){&w, measure, retire, corrupt});
    assert(basis_send(&w.host, action, NULL, 0));
    if (mixed) assert(basis_send(&w.host, BASIS_TINT, NULL, 0));
    assert(!basis_tick(&w.host));
    assert(w.damaged == 1 && !basis_tick(&w.host) && !basis_press(&w.host));
    assert(w.host.base == 1 && basis_stat(BASIS_COMMITS) == 1 && w.applied == 1 && !w.tinted);
    visible(&w, journey[0][BASIS_ROOT]);
    finish(&w);
}

// Exercise a successful borrowed event independently of the convenience
// wrapper. The caller can destroy the source before the queued work runs.
static void borrowed_caption(void) {
    Witness w;
    start(&w);
    moonbit_bytes_t event = moonbit_make_bytes_raw(160);
    uint32_t header[] = {0x45534142, 1, 160, w.host.generation, 1, BASIS_LABEL, BASIS_CAPTION, 64};
    for (size_t i = 0; i < ROWS(header); ++i) put(event+4*i, header[i]);
    for (int i = 32; i < 160; i += 4) put(event+i, 0x00310031);
    assert(basis_enqueue(event, 160));
    assert(Moonbit_rc_count(Moonbit_object_header(event)) == 1);
    memset(event, 0, 160);
    moonbit_decref(event);
    assert(basis_tick(&w.host) && w.host.base == 2);
    assert(w.pool[w.shown].length == 64);
    for (int i = 0; i < 64; ++i) assert(w.pool[w.shown].units[i] == '1');
    finish(&w);
}

static void lifetime(void) {
    Witness w;
    start(&w);
    assert(basis_send(&w.host, BASIS_CANCEL, NULL, 0) && basis_tick(&w.host));
    assert(w.host.base == 1 && w.measured == 1);
    const uint16_t text[] = {'A', 0, 0xd83d, 0xde00};
    assert(!basis_send(&w.host, BASIS_CAPTION, text, 65));
    assert(!basis_send(&w.host, BASIS_CAPTION, text, 3));
    assert(basis_send(&w.host, BASIS_CAPTION, text, 4) && basis_tick(&w.host));
    assert(w.pool[w.shown].length == 4 && !memcmp(text, w.pool[w.shown].units, sizeof text));
    assert(basis_press(&w.host) && basis_send(&w.host, BASIS_TINT, NULL, 0) && basis_tick(&w.host));
    assert(w.host.base == 3 && w.tinted);
    visible(&w, journey[2][BASIS_ROOT]);
    assert(basis_press(&w.host) && basis_stat(BASIS_QUEUED) == 1);
    finish(&w);
    assert(w.applied == 3);
}

int main(void) {
    replay();
    borrowed_caption();
    bad_event(NULL);
    for (size_t i = 0; i < ROWS(event_faults); i++) bad_event(event_faults[i]);
    for (size_t i = 0; i < ROWS(view_faults); i++) bad_frame(view_faults[i], BASIS_PRESS, 0);
    for (size_t i = 0; i < ROWS(ink_faults); i++) bad_frame(ink_faults[i], BASIS_TINT, 0);
    for (size_t i = 0; i < ROWS(mixed_faults); i++) bad_frame(mixed_faults[i], BASIS_PRESS, 1);
    for (int i = 0; i < 1000; ++i) lifetime();
    printf("C11 root=%d rejected_events=%zu rejected_frames=%zu lifecycle=1000 clean=1\n",
           BASIS_ROOT, ROWS(event_faults)+1, ROWS(view_faults)+ROWS(ink_faults)+ROWS(mixed_faults));
}
