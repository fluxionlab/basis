#include "basis.h"
#include "journey.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

// Record only accepted input and applied commands. Rejection coverage comes
// from each malformed frame's original wire op, before fault injection.
static uint32_t events, commands, controls, rejected;

static uint32_t bit(uint32_t id) {
    assert(id > 0 && id < 32);
    return 1u << id;
}

typedef struct {
    uint16_t units[64];
    int length, live, draws;
} Paragraph;

typedef struct {
    BasisHost host;
    int measured, retired, shown, applied, tinted, damaged;
    int candidate, reject, submissions, freed;
    int interrupt, partial;
    int order, title, allocated;
    unsigned mounted, created[4], destroyed[4];
    BasisHost *peer;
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
    for (int i = 1; i < id; ++i) {
        Paragraph *old = &w->pool[i];
        if (!old->live && old->length == length &&
            !memcmp(text, old->units, 2 * (size_t)length)) {
            id = i;
            break;
        }
    }
    Paragraph *p = &w->pool[id];
    if (!p->length) w->allocated++;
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

static void collect(Witness *w, int id) {
    if (id && id != w->shown && id != w->title && id != w->candidate &&
        !w->pool[id].draws && !w->pool[id].live) {
        assert(w->pool[id].length);
        w->pool[id].length = 0;
        w->freed++;
    }
}

static void retire(void *context, int32_t id) {
    Witness *w = context;
    assert(id > 0 && id <= w->measured && w->pool[id].live);
    w->pool[id].live = 0;
    w->retired++;
    collect(w, id);
}

static int apply(void *context, const BasisBatch *batch) {
    Witness *w = context;
    int id = batch->views[BASIS_LABEL].paragraph;
    if ((batch->changed & (1u << BASIS_LABEL)) &&
        (id <= 0 || id > w->measured || !w->pool[id].live)) return 0;
    assert(!basis_tick(&w->host));
    if (!w->applied && !batch->structure) assert(batch->changed == 14);
    else if (!batch->structure && w->host.label && w->host.button_tag && !w->host.hidden)
        assert(batch->changed == 14 || batch->changed == (1u << BASIS_LABEL) ||
               (!batch->changed && batch->ink_changed));
    if (batch->shared && !id) id = w->shown;
    assert(!w->candidate);
    w->submissions++;
    w->candidate = id;
    int previous = w->shown;
    if (w->reject == 2) {
        assert(w->host.button_tag == 7 && batch->button_tag == 11 && batch->structure);
        assert(!batch->changed && !id);
        return 0;
    }
    if (w->reject == 3) {
        assert(id == 2 && w->pool[id].live && w->pool[id].units[0] == 'B');
        assert(previous == 1 && w->title == 1 && !w->pool[1].live && w->pool[1].draws == 2);
        w->candidate = 0;
        collect(w, id);
        return 0;
    }
    if (w->reject) {
        assert(w->candidate == 2 && w->pool[id].live && batch->ink_changed && batch->tinted);
        assert(previous == 1 && !w->pool[previous].live && w->pool[previous].length);
        assert(w->host.base == 1 && w->applied == 1);
        w->reject = 0;
        w->candidate = 0;
        collect(w, id);
        return 0;
    }
    if (w->interrupt == 1) {
        assert(!w->applied && !w->host.base && w->candidate);
        w->views[BASIS_COLUMN] = batch->views[BASIS_COLUMN];
        assert(basis_press(&w->host) && basis_send(&w->host, BASIS_CANCEL, NULL, 0));
        uint16_t text[] = {'A'};
        assert(basis_send(w->peer, BASIS_CAPTION, text, 1));
        text[0] = 0xd800;
        assert(!basis_send(w->peer, BASIS_CAPTION, text, 1));
        w->views[BASIS_COLUMN] = (BasisView){0};
        w->candidate = 0;
        w->interrupt = 0;
        return 0;
    }
    if (w->interrupt) {
        assert(batch->changed == (1u << BASIS_LABEL) && batch->ink_changed && batch->tinted);
        BasisView saved = w->views[BASIS_LABEL];
        w->views[BASIS_LABEL] = batch->views[BASIS_LABEL];
        w->shown = id;
        w->partial++;
        // Interrupt between the paragraph and color writes. Both the old
        // display and the new candidate remain pinned during rollback.
        assert(previous == 1 && !w->pool[previous].live && w->pool[previous].length > 0);
        assert(w->shown != previous && w->candidate == id && w->pool[id].live);
        assert(!w->tinted && w->host.base == 1 && w->applied == 1);
        if (w->interrupt == 4) {
            BasisHost *h = &w->host;
            assert(!basis_tick(w->peer) && !basis_close(h) && !basis_close(w->peer));
            assert(!basis_viewport(h, 480, 320, 2));
            assert(basis_press(h));
            assert(!basis_send_from(h, h->generation, 3, BASIS_PRESS, NULL, 0));
            assert(basis_send(h, BASIS_CANCEL, NULL, 0));
            assert(!basis_send_from(h, h->generation, 1, BASIS_PRESS, NULL, 0));
            assert(!basis_send_from(h, w->peer->generation, 5, BASIS_PRESS, NULL, 0));
            assert(!basis_send_from(w->peer, h->generation, 1, BASIS_PRESS, NULL, 0));
        }
        w->views[BASIS_LABEL] = saved;
        w->shown = previous;
        w->candidate = 0;
        collect(w, id);
        return 0;
    }
    // Apply the decoded topology first. The tag is published by basis_commit
    // only after this callback succeeds.
    unsigned target = 2u | (batch->label ? 4u : 0u) |
        (batch->button_tag ? 8u : 0u);
    for (int slot = 1; slot <= 3; ++slot) {
        if ((target & bit(slot)) && !(w->mounted & bit(slot))) w->created[slot]++;
    }
    w->mounted |= target;
    w->order = batch->label ? 2 : 0;
    if (batch->button_tag && !batch->hidden)
        w->order = batch->reverse ? 32 : w->order * 10 + 3;
    assert(!(batch->changed & ~w->mounted));
    if (batch->structure) commands |= bit(BASIS_STRUCTURE);
    if (batch->changed) commands |= bit(BASIS_VIEW);
    if (batch->ink_changed) commands |= bit(BASIS_INK);
    controls |= batch->changed;
    if (id) w->shown = id;
    for (int slot = 1; slot <= 3; ++slot)
        if (batch->changed & (1u << slot)) w->views[slot] = batch->views[slot];
    if (batch->ink_changed) w->tinted = batch->tinted;
    w->title = batch->shared ? id : 0;
    if (!batch->label) {
        w->shown = 0;
        w->tinted = 0;
    }
    for (int slot = 2; slot <= 3; ++slot) {
        if ((w->mounted & bit(slot)) && !(target & bit(slot))) {
            w->destroyed[slot]++;
            w->views[slot] = (BasisView){0};
        }
    }
    w->mounted = target;
    w->applied++;
    w->candidate = 0;
    collect(w, previous);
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

static void prepare(Witness *w) {
    *w = (Witness){.host = {.context = w, .measure = measure, .release = retire, .apply = apply}};
}

static void start(Witness *w) {
    prepare(w);
    assert(basis_open(&w->host, 320, 480, 2));
    assert(!basis_press(&w->host));
    assert(basis_tick(&w->host) && w->host.base == 1);
    visible(w, journey[0][BASIS_ROOT]);
}

static void detach(Witness *w) {
    assert(w->retired == w->measured);
    int previous = w->shown;
    w->shown = w->title = 0;
    collect(w, previous);
    assert(!w->candidate && w->freed == w->allocated);
    for (int i = 1; i <= w->measured; i++)
        assert(!w->pool[i].length && !w->pool[i].live);
}

static void finish(Witness *w) {
    assert(basis_close(&w->host) && w->retired == w->measured);
    assert(!basis_tick(&w->host) && !basis_press(&w->host) && !basis_close(&w->host));
    assert(basis_stat(w->host.instance, 0) == -1);
    detach(w);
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
        assert((int)w.host.sequence == step[3] && basis_stat(w.host.instance, BASIS_INPUTS) == step[3]);
        assert((int)w.host.base == commits && basis_stat(w.host.instance, BASIS_COMMITS) == commits && w.applied == commits);
        assert(w.tinted == (step[6] == 2) && w.measured == reads && w.retired == reads-1);
        assert(basis_stat(w.host.instance, BASIS_TEXT_READS) == reads && basis_stat(w.host.instance, BASIS_COLOR_READS) == step[6]);
        assert(basis_stat(w.host.instance, BASIS_BUILDS) == 1 && basis_stat(w.host.instance, BASIS_SOLVES) == reads);
        assert(basis_stat(w.host.instance, BASIS_HITS) == reads-1 && basis_stat(w.host.instance, BASIS_MISSES) == 1+reads*3);
        assert(basis_stat(w.host.instance, BASIS_BOXES) == (BASIS_ROOT == 1 ? reads + 2 : 3));
        assert(basis_stat(w.host.instance, BASIS_COMMANDS) == commits+2);
        assert(basis_stat(w.host.instance, BASIS_BYTES) == commits*32 + (commits+2)*48);
        assert(basis_stat(w.host.instance, BASIS_SCOPES) > 1 && basis_stat(w.host.instance, BASIS_EFFECTS) == 2);
        assert(basis_stat(w.host.instance, BASIS_EDGES) > 0 && basis_stat(w.host.instance, BASIS_NODES) == 3);
        assert(!basis_stat(w.host.instance, BASIS_PENDING) && !basis_stat(w.host.instance, BASIS_QUEUED));
        printf("root=%d step=%zu value=%d measured=%d retired=%d stats:", BASIS_ROOT, i,
               step[BASIS_ROOT], w.measured, w.retired);
        for (int field = 0; field < BASIS_STAT_COUNT; ++field) printf(" %d", basis_stat(w.host.instance, field));
        puts("");
    }
    finish(&w);
}

// Compare the same ordered inputs on a fresh, fault-free mount. Frame
// counters differ across the runs because only one host rejected a frame.
typedef struct {
    BasisView views[4];
    Paragraph text;
    int tinted;
    uint32_t sequence;
} Snapshot;

static Snapshot snapshot(const Witness *w) {
    Snapshot result = {.text = w->pool[w->shown], .tinted = w->tinted,
                       .sequence = w->host.sequence};
    memcpy(result.views, w->views, sizeof result.views);
    return result;
}

static void compare(const Witness *w, const Snapshot *expected) {
    assert(w->host.sequence == expected->sequence && w->tinted == expected->tinted);
    const Paragraph *text = &w->pool[w->shown];
    assert(text->length == expected->text.length);
    assert(!memcmp(text->units, expected->text.units, 2 * (size_t)text->length));
    for (int slot = BASIS_COLUMN; slot <= BASIS_BUTTON; slot++) {
        BasisView v = w->views[slot], e = expected->views[slot];
        assert(v.x == e.x && v.y == e.y && v.width == e.width && v.height == e.height);
        assert(v.paragraph == e.paragraph && v.paragraph == (slot == BASIS_LABEL ? w->shown : 0));
    }
}

static void recover(const int (*path)[7], size_t count) {
    Snapshot expected[5];
    assert(count == ROWS(expected));
    for (int inject = 0; inject <= 1; inject++) {
        Witness w;
        start(&w);
        Snapshot initial = snapshot(&w);
        for (size_t i = 0; i < count; ++i) {
            const int *step = path[i];
            switch (step[0]) {
            case 0: break;
            case 1: assert(basis_press(&w.host)); break;
            case 2: assert(basis_send(&w.host, BASIS_TINT, NULL, 0)); break;
            case 4:
                assert(basis_press(&w.host) && basis_send(&w.host, BASIS_TINT, NULL, 0));
                w.reject = inject;
                break;
            default: assert(0);
            }
            int reject = inject && i == 0;
            int submissions = w.submissions;
            assert(basis_tick(&w.host) == !reject);
            assert(w.candidate == 0);
            if (!inject) {
                expected[i] = snapshot(&w);
                continue;
            }
            assert(w.submissions - submissions == (i != 2));
            int base = step[4], reads = step[5], commands[] = {5, 7, 7, 8, 9};
            assert((int)w.host.base == base && basis_stat(w.host.instance, BASIS_COMMITS) == base && w.applied == base);
            assert((int)w.host.sequence == step[3] && basis_stat(w.host.instance, BASIS_INPUTS) == step[3]);
            assert(w.measured == reads && w.retired == reads-1 && w.freed == reads-1-reject);
            if (reject) {
                initial.sequence = w.host.sequence;
                compare(&w, &initial);
                assert(w.shown == 1 && !w.pool[1].live && w.pool[2].live);
            } else {
                compare(&w, &expected[i]);
                assert(w.pool[w.shown].live);
            }
            visible(&w, step[BASIS_ROOT]);
            assert(w.tinted == (i == 1 || i == 2));
            assert(basis_stat(w.host.instance, BASIS_BUILDS) == 1 && basis_stat(w.host.instance, BASIS_TEXT_READS) == reads);
            assert(basis_stat(w.host.instance, BASIS_COLOR_READS) == step[6] && basis_stat(w.host.instance, BASIS_SOLVES) == reads);
            assert(basis_stat(w.host.instance, BASIS_HITS) == reads-1 && basis_stat(w.host.instance, BASIS_MISSES) == 1+reads*3);
            int boxes = BASIS_ROOT == 2 || path[1][0] || !i ? 3 : i == 4 ? 5 : 4;
            assert(basis_stat(w.host.instance, BASIS_BOXES) == boxes && basis_stat(w.host.instance, BASIS_COMMANDS) == commands[i]);
            assert(basis_stat(w.host.instance, BASIS_BYTES) == (base+1)*32 + commands[i]*48);
            assert(!basis_stat(w.host.instance, BASIS_PENDING) && !basis_stat(w.host.instance, BASIS_QUEUED));
            printf("S1 root=%d retry=%d row=%zu value=%d tint=%d base=%d candidate=%d freed=%d stats:",
                   BASIS_ROOT, path[1][0], i, step[BASIS_ROOT], w.tinted, base, w.candidate, w.freed);
            for (int field = 0; field < BASIS_STAT_COUNT; ++field) printf(" %d", basis_stat(w.host.instance, field));
            puts("");
        }
        finish(&w);
    }
}

static void close_rejected(void) {
    Witness w;
    start(&w);
    w.reject = 1;
    assert(basis_press(&w.host) && basis_send(&w.host, BASIS_TINT, NULL, 0));
    assert(!basis_tick(&w.host));
    assert(!w.candidate && !w.freed && w.retired == 1 && w.measured == 2);
    visible(&w, journey[0][BASIS_ROOT]);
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
    assert(!basis_enqueue(w.host.instance, bytes, fault ? len : len-1, 0));
    assert(Moonbit_rc_count(Moonbit_object_header(bytes)) == 1);
    moonbit_decref(bytes);
    assert(basis_tick(&w.host) && w.host.base == 1 && w.measured == 1 && !basis_stat(w.host.instance, BASIS_INPUTS));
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
    int ok = basis_commit(context, msg+1, damage(msg+1, length, w->fault));
    if (!ok) rejected |= bit(bytes[length-48]);
    return ok;
}

static void bad_frame(const int *fault, BasisEvent action, int mixed) {
    Witness w;
    start(&w);
    w.fault = fault;
    w.host.submit = corrupt;
    assert(basis_send(&w.host, action, NULL, 0));
    if (mixed) assert(basis_send(&w.host, BASIS_TINT, NULL, 0));
    assert(!basis_tick(&w.host));
    assert(w.damaged == 1);
    assert(w.host.base == 1 && basis_stat(w.host.instance, BASIS_COMMITS) == 1 && w.applied == 1 && !w.tinted);
    visible(&w, journey[0][BASIS_ROOT]);
    w.host.submit = NULL;
    assert(basis_tick(&w.host) && w.host.base == 2 && basis_stat(w.host.instance, BASIS_COMMITS) == 2);
    visible(&w, journey[action == BASIS_PRESS ? 2 : 0][BASIS_ROOT]);
    assert(w.tinted == (mixed || action == BASIS_TINT));
    assert(w.host.button_tag == (action == BASIS_REBIND ? 7u : 3u));
    assert(basis_press(&w.host));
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
    assert(basis_enqueue(w.host.instance, event, 160, 0));
    assert(Moonbit_rc_count(Moonbit_object_header(event)) == 1);
    memset(event, 0, 160);
    moonbit_decref(event);
    assert(basis_tick(&w.host) && w.host.base == 2);
    assert(w.pool[w.shown].length == 64);
    for (int i = 0; i < 64; ++i) assert(w.pool[w.shown].units[i] == '1');
    finish(&w);
}

static void send_observed(Witness *w, BasisEvent event, const uint16_t *text, int32_t units) {
    BasisHost *h = &w->host;
    assert(!basis_send_tagged(h, h->generation, h->sequence + 1, 0, event, text, units));
    assert(basis_send(h, event, text, units));
    events |= bit(event);
}

static void lifetime(void) {
    Witness w;
    start(&w);
    send_observed(&w, BASIS_CANCEL, NULL, 0);
    assert(basis_tick(&w.host));
    assert(w.host.base == 1 && w.measured == 1);
    const uint16_t text[] = {'A', 0, 0xd83d, 0xde00};
    assert(!basis_send(&w.host, BASIS_CAPTION, text, 65));
    assert(!basis_send(&w.host, BASIS_CAPTION, text, 3));
    send_observed(&w, BASIS_CAPTION, text, 4);
    assert(basis_tick(&w.host));
    assert(w.pool[w.shown].length == 4 && !memcmp(text, w.pool[w.shown].units, sizeof text));
    send_observed(&w, BASIS_PRESS, NULL, 0);
    send_observed(&w, BASIS_TINT, NULL, 0);
    assert(basis_tick(&w.host));
    assert(w.host.base == 3 && w.tinted);
    visible(&w, journey[2][BASIS_ROOT]);
    assert(basis_press(&w.host) && basis_stat(w.host.instance, BASIS_QUEUED) == 1);
    finish(&w);
    assert(w.applied == 3);
}

static void trace(const Witness *w, int path, size_t row) {
    int32_t instance = w->host.instance;
    assert(basis_stat(instance, BASIS_BUILDS) == 1 && basis_stat(instance, BASIS_NODES) == 3);
    assert(!basis_stat(instance, BASIS_PENDING) && !w->candidate);
    assert(basis_stat(instance, BASIS_COMMITS) == (int)w->host.base);
    assert(basis_stat(instance, BASIS_INPUTS) == (int)w->host.sequence);
    assert(w->applied == (int)w->host.base);
    printf("S%d root=%d row=%zu value=", path, BASIS_ROOT, row);
    for (int i = 0; i < w->pool[w->shown].length; ++i) putchar(w->pool[w->shown].units[i]);
    printf(" tint=%d base=%u measured=%d retired=%d freed=%d stats=",
           w->tinted, w->host.base, w->measured, w->retired, w->freed);
    for (int i = 0; i < BASIS_STAT_COUNT; ++i) printf("%s%d", i ? "," : "", basis_stat(instance, i));
    puts("");
}

static void callback_on_first_frame(void) {
    Witness w, peer;
    prepare(&w);
    start(&peer);
    w.peer = &peer.host;
    w.interrupt = 1;
    assert(basis_open(&w.host, 320, 480, 2));
    assert(!basis_tick(&w.host) && !w.host.base && !w.shown && !w.candidate);
    assert(!basis_press(&w.host) && !w.views[BASIS_COLUMN].width);
    assert(basis_stat(w.host.instance, BASIS_QUEUED) == 2 && w.host.sequence == 2);
    assert(basis_stat(peer.host.instance, BASIS_QUEUED) == 1 && peer.host.sequence == 1);
    assert(basis_tick(&w.host) && w.host.base == 1);
    visible(&w, journey[2][BASIS_ROOT]);
    visible(&peer, journey[0][BASIS_ROOT]);
    assert(basis_tick(&peer.host) && peer.host.base == 2);
    assert(peer.pool[peer.shown].length == 1 && peer.pool[peer.shown].units[0] == 'A');
    finish(&w);
    finish(&peer);
}

static void interrupt_replay(void) {
    Witness hosts[2], refs[2];
    for (int i = 0; i < 2; ++i) {
        start(&hosts[i]);
        start(&refs[i]);
    }
    assert(hosts[0].host.instance != hosts[1].host.instance);
    assert(!basis_open(&hosts[0].host, 320, 480, 2));
    Snapshot initial = snapshot(&hosts[0]);
    for (size_t i = 0; i < ROWS(interleaved); ++i) {
        const int *row = interleaved[i];
        int k = row[0], action = row[1];
        Witness *w = &hosts[k], *other = &hosts[1-k], *r = &refs[k];
        int calls = w->submissions, peer_calls = other->submissions;
        BasisHost *h = &w->host;
        w->interrupt = action == 4 || action == 5 ? action : 0;
        w->peer = &other->host;
        switch (action) {
        case 4:
            assert(basis_press(h) && basis_send(h, BASIS_TINT, NULL, 0));
            assert(basis_press(&r->host) && basis_send(&r->host, BASIS_TINT, NULL, 0));
            break;
        case 1: case 6:
            if (action == 6) {
                finish(other);
                finish(&refs[0]);
            }
            assert(basis_press(h) && basis_press(&r->host));
            break;
        case 0: case 5: break;
        default: assert(0);
        }
        assert(basis_tick(h) == !w->interrupt);
        assert(basis_tick(&r->host));
        if (action == 4)
            assert(basis_press(&r->host) && basis_send(&r->host, BASIS_CANCEL, NULL, 0));
        assert(w->submissions == calls + (i != 4) && other->submissions == peer_calls);
        assert(h->sequence == (unsigned)row[4] && h->base == (unsigned)row[5]);
        assert(basis_stat(h->instance, BASIS_QUEUED) == row[6]);
        assert(w->retired == w->measured-1 && w->freed == w->retired - !!w->interrupt);
        assert(w->tinted == (k == 0 && !w->interrupt));
        if (w->interrupt) {
            initial.sequence = h->sequence;
            compare(w, &initial);
            assert(w->partial == (action == 4 ? 1 : 2));
            assert(w->measured == w->partial + 1);
        } else {
            Snapshot expected = snapshot(r);
            compare(w, &expected);
        }
        visible(w, row[1+BASIS_ROOT]);
        trace(w, 2, i);
    }
    finish(&hosts[1]);
    finish(&refs[1]);
}

// Materialize a fresh reference at the final size. Paragraph numbers are
// pool-local. Compare the actual reference and text for each pool separately.
static void fresh_display(const Witness *w, int action, double width, double height) {
    Witness ref;
    prepare(&ref);
    assert(basis_open(&ref.host, width, height, 2) && basis_tick(&ref.host));
    assert(basis_press(&ref.host) && basis_send(&ref.host, BASIS_TINT, NULL, 0));
    if (action == 1) assert(basis_press(&ref.host));
    assert(basis_tick(&ref.host));
    Snapshot expected = snapshot(&ref);
    assert(expected.views[BASIS_LABEL].paragraph == ref.shown && ref.pool[ref.shown].live);
    assert(w->pool[w->shown].live && w->shown == w->views[BASIS_LABEL].paragraph);
    expected.views[BASIS_LABEL].paragraph = w->shown;
    compare(w, &expected);
    finish(&ref);
}

static void rotate_replay(void) {
    Witness hosts[2], *w = &hosts[0];
    start(w);
    assert(!basis_viewport(&w->host, 0, 480, 2));
    assert(!basis_replace(&w->host, &w->host, 320, 480, 2));
    int32_t instance = w->host.instance;
    for (size_t i = 0; i < ROWS(rotated); ++i) {
        const int *row = rotated[i];
        int action = row[0], width = row[5], height = row[6];
        Witness *old = w;
        switch (action) {
        case 0: break;
        case 1: assert(basis_press(&w->host)); break;
        case 4: assert(basis_press(&w->host) && basis_send(&w->host, BASIS_TINT, NULL, 0)); break;
        case 7: assert(basis_viewport(&w->host, width, height, 2)); break;
        case 8:
            w = old == &hosts[0] ? &hosts[1] : &hosts[0];
            prepare(w);
            assert(!basis_replace(&old->host, &w->host, width, 0, 2));
            assert(basis_replace(&old->host, &w->host, width, height, 2));
            assert(w->host.generation > old->host.generation && w->host.instance == instance);
            assert(!basis_press(&old->host) && !basis_tick(&old->host) && !basis_close(&old->host));
            assert(!basis_stat(instance, BASIS_COMMITS) && !w->shown && !w->host.base);
            assert(old->pool[old->shown].length && !old->pool[old->shown].live);
            detach(old);
            break;
        default: assert(0);
        }
        int calls = w->submissions;
        assert(basis_tick(&w->host));
        assert(w->submissions == calls + (action != 0));
        if (action == 8) {
            assert(w->shown == 1 && w->measured == 1);
            assert(!basis_send_from(&w->host, old->host.generation, w->host.sequence+1, BASIS_PRESS, NULL, 0));
            assert(!basis_send_from(&w->host, w->host.generation, w->host.sequence, BASIS_PRESS, NULL, 0));
        }
        assert((int)w->host.base == row[4] && (int)w->host.sequence == row[3]);
        assert(w->tinted && !basis_stat(instance, BASIS_QUEUED));
        assert(w->views[BASIS_COLUMN].width == width && w->views[BASIS_COLUMN].height == height);
        assert(w->views[BASIS_BUTTON].x == width/2-80 && w->views[BASIS_BUTTON].y == height/2-10);
        if (width == 320) visible(w, row[BASIS_ROOT]);
        fresh_display(w, action, width, height);
        trace(w, 3, i);
    }
    finish(w);
}

static void trace_structure(const Witness *w, int path, size_t row) {
    int draws = 0;
    for (int i = 1; i <= w->measured; ++i) draws += w->pool[i].draws;
    assert(!w->candidate && w->applied == (int)w->host.base);
    printf("S%d root=%d row=%zu tag=%u order=%d shown=%d title=%d draws=%d measured=%d retired=%d freed=%d stats=",
           path, BASIS_ROOT, row, w->host.button_tag, w->order, w->shown, w->title,
           draws, w->measured, w->retired, w->freed);
    for (int field = 0; field < BASIS_STAT_COUNT; ++field)
        printf("%s%d", field ? "," : "", basis_stat(w->host.instance, field));
    puts("");
}

static void topology_replay(void) {
    Witness w, ref;
    start(&w);
    start(&ref);
    BasisHost *h = &w.host;
    for (size_t i = 0; i < ROWS(topology); ++i) {
        const int *step = topology[i];
        int action = step[0];
        if (action) {
            BasisEvent event = (BasisEvent)(action < 0 ? -action : action);
            send_observed(&w, event, NULL, 0);
            assert(basis_send(&ref.host, event, NULL, 0));
        }
        int calls = w.submissions, before = basis_stat(h->instance, BASIS_COMMANDS);
        w.reject = action < 0 ? 2 : 0;
        assert(basis_tick(h) == (action >= 0) && basis_tick(&ref.host));
        assert(w.submissions == calls + !!step[6]);
        assert(basis_stat(h->instance, BASIS_COMMANDS) == before + step[6]);
        assert((int)h->button_tag == step[1] && w.order == step[2]);
        assert((int)h->sequence == step[3] && (int)h->base == step[4]);
        assert(basis_stat(h->instance, BASIS_NODES) == step[5]);
        assert(basis_stat(h->instance, BASIS_BUILDS) == 1);
        assert(w.created[1] == 1 && w.created[2] == 1 && w.created[3] == 1);
        assert(!w.destroyed[1] && !w.destroyed[2] && w.destroyed[3] == !h->button_tag);
        assert(!basis_send_tagged(h, h->generation, h->sequence+1, 3, BASIS_PRESS, NULL, 0));
        assert(!basis_send_tagged(h, h->generation, h->sequence+1, 11, BASIS_PRESS, NULL, 0));
        assert(!basis_send_tagged(h, ref.host.generation, h->sequence+1, 7, BASIS_PRESS, NULL, 0));
        assert(!basis_send_tagged(h, h->generation, h->sequence, 7, BASIS_PRESS, NULL, 0));
        if (w.order == 2) {
            assert(!basis_press(h));
            assert(w.views[BASIS_LABEL].y == 222);
        } else {
            assert(w.views[BASIS_BUTTON].x == 80 && w.views[BASIS_BUTTON].y == (w.order == 32 ? 194 : 230));
            assert(w.views[BASIS_LABEL].y == (w.order == 32 ? 250 : 194));
        }
        assert(w.order == ref.order && h->hidden == ref.host.hidden);
        assert(ref.host.button_tag == (action < 0 ? 11 : h->button_tag));
        Snapshot target = snapshot(&ref);
        compare(&w, &target);
        assert(w.tinted == (i >= 7));
        if (i <= 1) visible(&w, journey[i ? 2 : 0][BASIS_ROOT]);
        trace_structure(&w, 4, i);
    }
    finish(&ref);
    finish(&w);
}

static void ownership_replay(void) {
    Witness w, ref;
    start(&w);
    start(&ref);
    Paragraph *a = &w.pool[1];
    int length = a->length;
    const uint16_t b[] = {'B'};
    for (size_t i = 0; i < ROWS(ownership); ++i) {
        const int *step = ownership[i];
        int action = step[0];
        Witness *hosts[] = {&w, &ref};
        for (size_t k = 0; k < ROWS(hosts); ++k) {
            if (action == -4) send_observed(hosts[k], BASIS_CAPTION, b, 1);
            else if (action == 12) send_observed(hosts[k], BASIS_CAPTION, a->units, length);
            else send_observed(hosts[k], (BasisEvent)action, NULL, 0);
        }
        assert(basis_tick(&ref.host));
        int calls = w.submissions;
        w.reject = action < 0 ? 3 : 0;
        assert(basis_tick(&w.host) == (action >= 0));
        assert(w.submissions - calls == (i != 2));
        if (!i) {
            w.pool[w.shown].draws++;
            w.pool[w.title].draws++;
        }
        assert((int)w.host.base == step[1] && (size_t)w.host.sequence == i+1);
        assert(w.measured == step[2] && w.retired == step[3] && w.freed == step[4]);
        assert(w.shown == step[6] && w.title == (step[5] == 2 ? step[6] : 0));
        assert(a->draws == 2 && a->length == length);
        assert(a->live == (step[6] == 1 && action >= 0));
        if (step[5] == 2) visible(&w, journey[step[6] == 4 ? 2 : 0][BASIS_ROOT]);
        if (action >= 0) {
            Snapshot expected = snapshot(&ref);
            expected.views[BASIS_LABEL].paragraph = w.shown;
            assert(ref.order == w.order && !!ref.title == !!w.title);
            assert(ref.host.button_tag == w.host.button_tag);
            compare(&w, &expected);
        }
        trace_structure(&w, 5, i);
    }
    finish(&ref);
    assert(w.destroyed[2] == 1 && w.destroyed[3] == 1);
    assert(basis_close(&w.host) && w.retired == w.measured && !w.candidate);
    assert(a->draws == 2 && !a->live && a->length);
    a->draws--;
    collect(&w, 1);
    assert(w.freed == 2 && a->length);
    a->draws--;
    collect(&w, 1);
    assert(w.freed == 3 && !a->length);
    detach(&w);
}

// Exercise real native measurement at the signed wire boundary.
typedef struct { int32_t token; int applied, retired; const BasisShape *metric; } Boundary;

static BasisShape boundary_measure(void *context, const uint16_t *text, int32_t length, double size) {
    Boundary *b = context;
    assert(length && text && size == 36);
    return b->metric ? *b->metric : (BasisShape){b->token, 20, 36, 20};
}

static void boundary_release(void *context, int32_t token) {
    Boundary *b = context;
    assert(token > 0 && token == b->token && !b->retired);
    b->retired++;
}

static int boundary_apply(void *context, const BasisBatch *batch) {
    Boundary *b = context;
    assert(batch->views[BASIS_LABEL].paragraph == b->token && b->token > 0);
    assert(!batch->views[BASIS_COLUMN].paragraph && !batch->views[BASIS_BUTTON].paragraph);
    if (b->metric) {
        BasisView label = batch->views[BASIS_LABEL];
        assert(label.width == .5 && label.height == .5);
        assert(label.y + label.height == batch->views[BASIS_BUTTON].y);
    }
    b->applied++;
    return 1;
}

static void paragraph_limits(void) {
    const int32_t ids[] = {0, 1, INT32_MAX, INT32_MIN};
    for (size_t i = 0; i < ROWS(ids); i++) {
        Boundary b = {.token = ids[i]};
        BasisHost h = {.context = &b, .measure = boundary_measure, .release = boundary_release,
                       .apply = boundary_apply};
        assert(basis_open(&h, 320, 480, 2));
        assert(basis_tick(&h) == (ids[i] > 0));
        assert(b.applied == (ids[i] > 0) && h.base == (unsigned)b.applied);
        assert(!b.retired && basis_close(&h) && b.retired == b.applied);
    }
    // A positive subpixel line can take the minimum size. Invalid metrics
    // still fail before any mutation, and retire the returned token once.
    const BasisShape metrics[] = {
        {1, .125, .125, .1}, {1, -1, 2, 1}, {1, 0, 0, 0}, {1, 0, 1, 2},
        {1, 1, 1, -1}, {1, NAN, 1, 1}, {1, INFINITY, 1, 1}
    };
    for (size_t i = 0; i < ROWS(metrics); i++) {
        Boundary b = {.token = 1, .metric = &metrics[i]};
        BasisHost h = {.context = &b, .measure = boundary_measure, .release = boundary_release,
                       .apply = boundary_apply};
        assert(basis_open(&h, 320, 480, 2));
        assert(basis_tick(&h) == (i == 0));
        assert(b.applied == (i == 0) && h.base == (unsigned)b.applied);
        assert(basis_close(&h) && b.retired == 1);
    }
}

static BasisShape caption_measure(void *context, const uint16_t *text, int32_t n, double size) {
    BasisShape shape = measure(context, text, n, size);
    for (size_t i = 0; i < ROWS(captions); i++)
        if (n == 1 && text[0] == captions[i][0]) shape.width = captions[i][1] / 8.0;
    return shape;
}

static void caption_recovery(void) {
    for (size_t i = 0; i < ROWS(captions); i++) {
        uint16_t unit = (uint16_t)captions[i][0];
        Witness old, ref, next;
        Witness *pair[] = {&old, &ref};
        for (size_t k = 0; k < ROWS(pair); k++) {
            Witness *w = pair[k];
            start(w);
            w->host.measure = caption_measure;
            w->reject = !k;
            assert(basis_press(&w->host) && basis_send(&w->host, BASIS_TINT, NULL, 0));
            assert(basis_tick(&w->host) == !!k);
            if (!k) {
                assert(w->host.base == 1 && !w->tinted && !w->freed && w->retired == 1);
                visible(w, journey[0][BASIS_ROOT]);
            }
            assert(basis_send(&w->host, BASIS_CAPTION, &unit, 1) && basis_tick(&w->host));
            assert(w->host.sequence == 3 && w->tinted && w->order == 23);
            assert(w->pool[w->shown].length == 1 && w->pool[w->shown].units[0] == unit);
            assert(w->views[BASIS_LABEL].width == (captions[i][1] < 4 ? .5 : 1.));
        }
        Snapshot expected = snapshot(&ref);
        compare(&old, &expected);
        assert(old.host.base == 2 && old.freed == 2 && old.submissions == 3);
        assert(basis_tick(&old.host) && old.submissions == 3 && old.host.base == 2);
        for (size_t k = 0; k < ROWS(pair); k++) {
            Witness *w = pair[k];
            assert(basis_send(&w->host, BASIS_SHARE, NULL, 0) && basis_tick(&w->host));
            assert(basis_viewport(&w->host, 320, 480, 1) && basis_tick(&w->host));
            assert(w->views[BASIS_LABEL].width == 1 && w->title == w->shown);
        }
        int draw = old.title;
        old.pool[draw].draws++;
        prepare(&next);
        next.host.measure = caption_measure;
        assert(basis_replace(&old.host, &next.host, 320, 480, 4));
        old.title = old.shown = 0;
        collect(&old, draw);
        assert(old.pool[draw].length && !old.pool[draw].live);
        assert(basis_tick(&next.host) && next.host.base == 1 && next.title == 1);
        assert(next.views[BASIS_LABEL].width == (captions[i][1] < 2 ? .25 : 1.));
        assert(basis_viewport(&ref.host, 320, 480, 4) && basis_tick(&ref.host));
        expected = snapshot(&ref);
        expected.views[BASIS_LABEL].paragraph = 1;
        compare(&next, &expected);
        old.pool[draw].draws--;
        collect(&old, draw);
        detach(&old);
        int solves = basis_stat(next.host.instance, BASIS_SOLVES);
        int commands = basis_stat(next.host.instance, BASIS_COMMANDS);
        assert(basis_send(&next.host, BASIS_TINT, NULL, 0) && basis_tick(&next.host));
        assert(!next.tinted && basis_stat(next.host.instance, BASIS_SOLVES) == solves);
        assert(basis_stat(next.host.instance, BASIS_COMMANDS) == commands + 1);
        assert(basis_press(&next.host) && basis_tick(&next.host));
        assert(next.host.sequence == 6 && next.title == next.shown);
        assert(basis_stat(next.host.instance, BASIS_BUILDS) == 1);
        char digits[8];
        int n = snprintf(digits, sizeof digits, "%d", recovery[1][BASIS_ROOT]);
        assert(next.pool[next.shown].length == n);
        for (int j = 0; j < n; j++) assert(next.pool[next.shown].units[j] == digits[j]);
        finish(&next);
        finish(&ref);
        printf("FR03 root=%d row=%zu unit=%u\n", BASIS_ROOT, i, (unsigned)unit);
    }
}

static void pool_draw(void) {
    Witness old, next;
    start(&old);
    Paragraph *p = &old.pool[1];
    uint16_t b = 'B';
    assert(basis_send(&old.host, BASIS_CAPTION, &b, 1));
    assert(basis_send(&old.host, BASIS_CAPTION, p->units, p->length));
    assert(basis_tick(&old.host) && old.host.base == 1 && !old.retired && p->live);
    p->draws++;
    assert(basis_send(&old.host, BASIS_SHARE, NULL, 0));
    assert(basis_send(&old.host, BASIS_REBIND, NULL, 0));
    assert(basis_send(&old.host, BASIS_HIDE, NULL, 0));
    assert(basis_tick(&old.host) && !basis_press(&old.host));
    prepare(&next);
    assert(basis_replace(&old.host, &next.host, 320, 480, 2));
    old.shown = old.title = 0;
    collect(&old, 1);
    assert(!p->live && p->length && !old.freed);
    assert(basis_tick(&next.host) && next.host.button_tag == 7 && next.host.hidden);
    assert(next.shown == 1 && next.title == 1 && next.pool[1].live);
    assert(next.created[3] == 1 && !next.host.button_framed);
    assert(basis_send(&next.host, BASIS_SHOW, NULL, 0) && basis_tick(&next.host));
    assert(next.created[3] == 1 && next.host.button_framed);
    assert(basis_press(&next.host) && basis_tick(&next.host));
    visible(&next, journey[2][BASIS_ROOT]);
    finish(&next);
    assert(!old.freed && p->length && p->draws == 1);
    p->draws--;
    collect(&old, 1);
    detach(&old);
}

// Try every damaged variant of a real mixed candidate, including an
// invalid final record. None may enter apply or publish the new tag.
static int conflicting(void *context, const uint8_t *bytes, int32_t length) {
    Witness *w = context;
    assert(length == 224 && bytes[32] == BASIS_STRUCTURE && bytes[176] == BASIS_INK);
    assert(bytes[80] == BASIS_VIEW && bytes[128] == BASIS_VIEW);
    int button = bytes[84] == 7 ? 80 : 128;
    int label = button == 80 ? 128 : 80;
    assert(bytes[button+4] == 7 && bytes[label+4] == 2);
    for (int i = 0; i < 10; ++i) {
        uint8_t m[224];
        memcpy(m, bytes, sizeof m);
        switch (i) {
        case 0: memcpy(m+80, bytes+32, 48); break;
        case 1: memcpy(m+128, bytes+80, 48); break;
        case 2: put(m+button+4, 3); break;
        case 3: put(m+40, 1); put(m+52, 0); break;
        case 4: put(m+40, 3); break;
        case 5: memcpy(m+32, bytes+80, 48); memcpy(m+80, bytes+32, 48); break;
        case 6: memcpy(m+128, bytes+176, 48); memcpy(m+176, bytes+128, 48); break;
        case 7: put(m+label+8, 0x80000000u); break;
        case 8: put(m+184, 2); break;
        case 9: put(m+220, 1); break;
        }
        assert(!basis_commit(context, m, length));
        assert(w->host.base == 1 && w->host.button_tag == 3 && w->order == 23);
        assert(!w->tinted && w->applied == 1 && w->submissions == 1);
        visible(w, journey[0][BASIS_ROOT]);
        w->damaged++;
    }
    assert(basis_commit(context, bytes, length));
    assert(!basis_commit(context, bytes, length));
    return 1;
}

static void mixed_structure(void) {
    Witness w;
    start(&w);
    w.host.submit = conflicting;
    assert(basis_send(&w.host, BASIS_REBIND, NULL, 0));
    assert(basis_send(&w.host, BASIS_REORDER, NULL, 0));
    assert(basis_send(&w.host, BASIS_TINT, NULL, 0));
    assert(basis_tick(&w.host));
    assert(w.damaged == 10 && w.host.base == 2 && w.host.button_tag == 7);
    assert(w.tinted && w.order == 32 && w.views[BASIS_BUTTON].y == 194);
    finish(&w);
}

static int route_during_rebind(void *context, const BasisBatch *batch) {
    Witness *w = context;
    BasisHost *h = &w->host;
    assert(h->base == 1 && h->button_tag == 3 && batch->button_tag == 7);
    assert(!basis_send_tagged(h, h->generation, h->sequence+1, 7, BASIS_CANCEL, NULL, 0));
    assert(basis_send_tagged(h, h->generation, h->sequence+1, 3, BASIS_CANCEL, NULL, 0));
    return apply(context, batch);
}

static int copy_across_rebind(void *context, const uint8_t *bytes, int32_t length) {
    Witness *w = context;
    BasisHost *h = &w->host;
    assert(h->button_tag == 3 && basis_press(h));
    assert(basis_commit(context, bytes, length) && h->button_tag == 7);
    assert(!basis_send_tagged(h, h->generation, h->sequence+1, 3, BASIS_PRESS, NULL, 0));
    assert(basis_send(h, BASIS_CANCEL, NULL, 0));
    return 1;
}

static void bounded_callback_replay(void) {
    Witness w;
    start(&w);
    BasisHost *h = &w.host;
    h->apply = route_during_rebind;
    h->submit = copy_across_rebind;
    assert(basis_send(h, BASIS_REBIND, NULL, 0) && basis_tick(h));
    h->apply = apply;
    assert(h->sequence == 4 && basis_stat(h->instance, BASIS_QUEUED) == 3);
    uint32_t fields[] = {0x45534142, 1, 32, h->generation, 5, 3, BASIS_PRESS, 0};
    moonbit_bytes_t event = moonbit_make_bytes_raw(32);
    for (size_t i = 0; i < ROWS(fields); i++) put(event+4*i, fields[i]);
    assert(!basis_enqueue(h->instance, event, 32, 1));
    moonbit_decref(event);
    h->submit = NULL;
    assert(basis_tick(h) && h->base == 3 && !basis_stat(h->instance, BASIS_QUEUED));
    visible(&w, journey[2][BASIS_ROOT]);
    finish(&w);
}

// FR-02. Try every registered event on a first attachment. Seed and reference
// use identical actions. The reference delivers the valid event after commit.
typedef struct {
    Witness w;
    BasisHost *reference;
    BasisEvent event;
    uint32_t button;
    int interrupt, accepted;
} Attachment;

static int issue(BasisHost *h, BasisEvent event) {
    const uint16_t text = 'B';
    return event == BASIS_CAPTION ? basis_send(h, event, &text, 1) : basis_send(h, event, NULL, 0);
}

static void attach_fixture(Witness *w, const int *seed) {
    prepare(w);
    if (!seed[0]) {
        assert(basis_open(&w->host, 320, 480, 2));
        return;
    }
    Witness old;
    start(&old);
    for (int i = 0; i < 2 && seed[i]; ++i) assert(issue(&old.host, (BasisEvent)seed[i]));
    assert(basis_tick(&old.host));
    assert(basis_replace(&old.host, &w->host, 320, 480, 2));
    detach(&old);
}

static int attach_and_route(void *context, const BasisBatch *batch) {
    Attachment *probe = context;
    Witness *w = &probe->w;
    BasisHost *h = &w->host;
    assert(!h->base && !w->mounted && apply(context, batch));
    assert(probe->button == (batch->hidden ? 0 : batch->button_tag));
    uint32_t sequence = h->sequence + 1, wrong = probe->button == 3 ? 7 : 3;
    assert(!basis_tick(h) && !basis_close(h));
    assert(!basis_send_tagged(h, h->generation, sequence, wrong, BASIS_PRESS, NULL, 0));
    assert(!basis_send_from(h, h->generation-1, sequence, BASIS_REORDER, NULL, 0));
    assert(!basis_send_from(h, probe->reference->generation, sequence, BASIS_REORDER, NULL, 0));
    assert(!basis_send_from(h, h->generation, sequence+1, BASIS_REORDER, NULL, 0));
    probe->accepted = issue(h, probe->event);
    assert(!basis_send_from(h, h->generation, h->sequence, BASIS_REORDER, NULL, 0));
    if (!probe->interrupt) return 1;
    // No previous display exists. Drop the newly attached UI while
    // preserving the copied callback and the tree's reference for retry.
    memset(w->views, 0, sizeof w->views);
    w->shown = w->title = w->order = w->tinted = w->applied = 0;
    w->mounted = 0;
    return 0;
}

static int attachment_boundary(void *context, const uint8_t *bytes, int32_t n) {
    Witness *w = context;
    assert(!basis_press(&w->host) && !issue(&w->host, BASIS_REORDER));
    int ok = basis_commit(context, bytes, n);
    if (!ok) assert(!basis_press(&w->host) && !issue(&w->host, BASIS_REORDER));
    return ok;
}

static void first_attachments(void) {
    for (size_t row = 0; row < ROWS(attachments); ++row) {
        const int *seed = attachments[row];
        for (int interrupt = 0; interrupt <= 1; ++interrupt) {
            uint32_t tried = 0, accepted = 0;
            for (int code = BASIS_PRESS; code <= BASIS_REMOVELABEL; ++code) {
                Witness reference;
                Attachment probe = {.reference = &reference.host, .event = (BasisEvent)code,
                                    .button = (uint32_t)seed[2], .interrupt = interrupt};
                Witness *w = &probe.w;
                BasisHost *h = &w->host;
                attach_fixture(w, seed);
                attach_fixture(&reference, seed);
                assert(basis_tick(&reference.host));
                uint32_t sequence = h->sequence;
                int expected = code <= BASIS_CANCEL ? !!seed[2] : code <= BASIS_CAPTION ? seed[3] : 1;
                h->apply = attach_and_route;
                h->submit = attachment_boundary;
                assert(basis_tick(h) == !interrupt);
                assert(probe.accepted == expected && h->sequence == sequence + expected);
                assert(basis_stat(h->instance, BASIS_QUEUED) == expected);
                assert(h->base == (unsigned)!interrupt && basis_stat(h->instance, BASIS_COMMITS) == !interrupt);
                assert(!w->candidate && w->measured == seed[3] && !w->retired && !w->freed);
                if (interrupt) assert(!w->mounted && !w->shown && !issue(h, BASIS_REORDER));
                h->apply = apply;
                h->submit = NULL;
                tried |= bit(code);
                if (expected) {
                    assert(issue(&reference.host, probe.event));
                    accepted |= bit(code);
                }
                assert(basis_tick(h) && basis_tick(&reference.host));
                assert(!basis_stat(h->instance, BASIS_QUEUED) && basis_stat(h->instance, BASIS_BUILDS) == 1);
                assert(h->button_tag == reference.host.button_tag && h->hidden == reference.host.hidden);
                assert(w->order == reference.order && w->mounted == reference.mounted);
                assert(w->title == reference.title && w->shown == reference.shown);
                assert(w->retired == reference.retired && w->freed == reference.freed);
                uint32_t base = h->base;
                assert(basis_tick(h) && h->base == base);
                // A never-visible button can have no frame yet. Compare
                // every rectangle after showing it in both displays.
                if (h->hidden) {
                    assert(issue(h, BASIS_SHOW) && issue(&reference.host, BASIS_SHOW));
                    assert(basis_tick(h) && basis_tick(&reference.host));
                }
                Snapshot target = snapshot(&reference);
                compare(w, &target);
                finish(w);
                finish(&reference);
            }
            printf("FR02 root=%d row=%zu abort=%d tried=%u accepted=%u\n",
                   BASIS_ROOT, row, interrupt, tried, accepted);
        }
    }
}

int main(void) {
    caption_recovery();
    first_attachments();
    bounded_callback_replay();
    paragraph_limits();
    pool_draw();
    mixed_structure();
    topology_replay();
    ownership_replay();
    callback_on_first_frame();
    interrupt_replay();
    rotate_replay();
    replay();
    recover(recovery, ROWS(recovery));
    recover(idle_recovery, ROWS(idle_recovery));
    close_rejected();
    borrowed_caption();
    bad_event(NULL);
    for (size_t i = 0; i < ROWS(event_faults); i++) bad_event(event_faults[i]);
    for (size_t i = 0; i < ROWS(view_faults); i++) bad_frame(view_faults[i], BASIS_PRESS, 0);
    for (size_t i = 0; i < ROWS(ink_faults); i++) bad_frame(ink_faults[i], BASIS_TINT, 0);
    for (size_t i = 0; i < ROWS(mixed_faults); i++) bad_frame(mixed_faults[i], BASIS_PRESS, 1);
    for (size_t i = 0; i < ROWS(structure_faults); i++) bad_frame(structure_faults[i], BASIS_REBIND, 0);
    for (int i = 0; i < 1000; ++i) lifetime();
    printf("K2 events=%u commands=%u controls=%u rejected=%u\n",
           events, commands, controls, rejected);
    printf("C11 root=%d rejected_events=%zu rejected_frames=%zu lifecycle=1000 clean=1\n",
           BASIS_ROOT, ROWS(event_faults)+1, ROWS(view_faults)+ROWS(ink_faults)+ROWS(mixed_faults)+ROWS(structure_faults)+10);
}
