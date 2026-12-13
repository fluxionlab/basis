// Exercise the ordinary article archive with no replay-only exports.
#include "basis.h"
#include "wire.h"
#include "navigation_journey.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static int measured, retired;
static int previous_instance;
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

typedef struct {
    BasisHost host;
    int calls, layouts, writes, feedback, during_open;
    int mask, refuse, moving;
    EditorBox boxes[EDITOR_ROWS];
    EditorValue edit;
    double width, offset, translation, drawer_y;
} ArticleReplay;

static void haptic(void *context) {
    ArticleReplay *r = context;
    assert(!r->host.navigation.drawer && !r->host.navigation.transaction);
    ++r->feedback;
}

static int apply_article(void *context, const EditorBatch *batch) {
    ArticleReplay *r = context;
    if (r->refuse) {
        BasisHost *h = &r->host;
        assert(batch->navigation.changed && !batch->navigation.drawer && batch->navigation.page == 1);
        assert(!basis_tick(h));
        assert(!editor_back_at(h, h->instance, h->generation, h->navigation.drawer,
                               EDITOR_BACKCOMMIT, r->refuse, 0, h->sequence));
        assert(editor_back(h, h->instance, h->generation, h->navigation.drawer,
                           EDITOR_BACKCOMMIT, r->refuse, 0));
        r->refuse = 0;
        return 0;
    }
    if (batch->column.changed) {
        ++r->layouts;
        assert(batch->column.width == (r->width == 844 ? 750 : 390));
    }
    if (batch->navigation.changed || batch->column.changed) {
        const EditorNavigation *nav = batch->navigation.changed ? &batch->navigation : &r->host.navigation;
        if (r->during_open && nav->drawer && !r->host.navigation.drawer) {
            BasisHost *h = &r->host;
            assert(editor_back(h, h->instance, h->generation, nav->page, EDITOR_OPENDRAWER, 0, 0));
            r->during_open = 0;
        }
        r->translation = nav->drawer ? 0 : nav->progress * r->width;
        r->drawer_y = nav->drawer ? nav->progress * 320 : 0;
    }
    if (batch->correct_offset) r->offset = batch->offset;
    for (int i = 0; i < batch->order.count; ++i) {
        int key = batch->order.rows[i].key;
        assert(key > 0 && key < EDITOR_ROWS);
        if (batch->changes[i].box.changed) r->boxes[key] = batch->changes[i].box;
        if (key == 3 && batch->changes[i].has_value) r->edit = batch->changes[i].value;
        r->layouts += batch->changes[i].box.changed;
        r->writes += batch->changes[i].has_value;
    }
    if (r->moving) {
        EditorOrder order = r->host.editors;
        EditorIdentity third = order.rows[2];
        order.rows[2] = order.rows[3];
        order.rows[3] = third;
        assert(batch->reordered && batch->order.count == order.count);
        assert(!memcmp(batch->order.rows, order.rows, (size_t)order.count * sizeof *order.rows));
        r->moving = 0;
    } else if (r->host.base) {
        int count = r->host.editors.count;
        if (count == 9 || r->width == 844) {
            assert(batch->reordered && batch->order.count == (r->width == 844 ? 9 : 17));
            assert(!memcmp(r->host.editors.rows, batch->order.rows, 9 * sizeof *batch->order.rows));
            return 1;
        }
        assert(batch->order.count == count + !!batch->reordered);
        assert(!memcmp(r->host.editors.rows, batch->order.rows, (size_t)count * sizeof *batch->order.rows));
        if (batch->reordered) assert(r->offset == 48 && batch->order.rows[count].key == 17);
    } else {
        assert(batch->order.rows[0].key == 1 && batch->changes[0].box.y == 0);
        assert(batch->column.y == 95 && batch->toolbar.y == 47 && batch->column.width == 390);
    }
    return 1;
}

static int submit_article(void *context, const uint8_t *bytes, int32_t length) {
    ArticleReplay *r = context;
    assert(++r->calls == 1);
    EditorBatch decoded;
    assert(editor_decode(&r->host, bytes, length, &decoded));
    for (int32_t pos = 32; pos < length; pos += (int32_t)word(bytes+pos+4)) {
        uint32_t code = word(bytes+pos);
        r->mask |= 1 << code;
        if (code == EDITOR_NAVIGATION) {
            uint8_t *bad = malloc((size_t)length);
            assert(bad);
            memcpy(bad, bytes, (size_t)length);
            bad[pos+28] = 1;
            assert(!editor_decode(&r->host, bad, length, &decoded));
            bad[pos+28] = bytes[pos+28];
            bad[pos+23] = 0x7f;
            bad[pos+22] = 0xf8;
            assert(!editor_decode(&r->host, bad, length, &decoded));
            free(bad);
        }
    }
    return basis_commit(context, bytes, length);
}

static void navigate(int capability, const int journey[][3], size_t length) {
    int modal = journey != n1, editing = modal && journey != n2;
    const char *group = journey == n3 ? "N3" : editing ? "N4" : modal ? "N2" : "N1";
    const uint16_t replacement[] = {0x4e2d, 0xd83d, 0xde42, 0x6587};
    int edited_index = 2;
    measured = retired = 0;
    ArticleReplay first_host = {.width = 390, .host = {.context = &first_host, .measure = no_plain, .rich = measure,
        .release = release, .apply_editors = apply_article, .submit = submit_article,
        .feedback = capability ? haptic : NULL}};
    ArticleReplay replacement_host = first_host;
    replacement_host.host.context = &replacement_host;
    ArticleReplay *r = &first_host;
    BasisHost *h = &r->host;
    assert(basis_open(h, 390, 844, 2));
    for (size_t i = 0; i < length; ++i) {
        int op = journey[i][0], id = journey[i][1];
        int32_t page = h->navigation.drawer ? h->navigation.drawer : h->navigation.page;
        r->mask = r->calls = 0;
        if (op == -2) {
            previous_instance = h->instance;
            assert(basis_close(h) && !h->navigation.page && !h->editors.count && !h->generation);
            assert(basis_stat(h->instance, BASIS_SCOPES) == -1 && retired == measured);
            printf("%s exit cap=%d clean=1 retired=%d feedback=%d\n", group, capability, retired, r->feedback);
            continue;
        } else if (op == -13) {
            r->width = 844;
            assert(basis_editor_viewport(h, 844, 390, 2, 47, 0, 47, 21, 0));
        } else if (op == -15) {
            r = &replacement_host;
            assert(basis_replace(h, &r->host, 390, 844, 2));
            assert(!h->navigation.page && !basis_tick(h) && !first_host.feedback);
            assert(r->host.instance == h->instance && r->host.generation > h->generation);
            assert(measured == retired);
            printf("N4 detach cap=%d step=%zu clean=1 retired=%d feedback=%d\n", capability, i, retired, first_host.feedback);
            measured = retired = 0;
            h = &r->host;
            assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0));
        } else if (op == -16) {
            BasisHost *old = &first_host.host;
            assert(!editor_back(old, old->instance, old->generation, page, EDITOR_BACKCOMMIT, id, 0));
            assert(!editor_back(h, h->instance, old->generation, page, EDITOR_BACKCOMMIT, id, 0));
            assert(previous_instance && previous_instance != h->instance);
            assert(!editor_back(h, previous_instance, h->generation, page, EDITOR_BACKCOMMIT, id, 0));
        } else if (op == EDITOR_BACKGROUND) {
            assert(editor_back(h, h->instance, h->generation, page, EDITOR_BACKCANCEL, id, 0));
            assert(editor_send(h, h->generation, 0, EDITOR_BACKGROUND, NULL, 0));
        } else if (op == 0 || op == -14) {
            r->width = 390;
            assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0));
        } else if (op == EDITOR_SNAPSHOT) {
            EditorIdentity field = h->editors.rows[edited_index];
            assert(field.key == id && r->edit.units == 4);
            ++r->edit.version;
            r->edit.focused = 1;
            if (journey[i][2]) {
                memcpy(r->edit.text, replacement, sizeof replacement);
                r->edit.start = 1;
                r->edit.end = 3;
            }
            assert(editor_send(h, h->generation, field.tag, EDITOR_SNAPSHOT, &r->edit, 0));
        } else if (op == EDITOR_MOVE) {
            EditorIdentity field = h->editors.rows[edited_index];
            assert(field.key == id);
            edited_index = journey[i][2];
            assert(editor_send(h, h->generation, field.tag, EDITOR_MOVE, NULL, edited_index));
            r->moving = 1;
        } else if (op == EDITOR_SCROLL) {
            r->offset = journey[i][2];
            assert(editor_scroll(h, h->generation, r->offset));
        } else if (op == -3 || op == -10 || op == -12) {
            EditorEvent second = op == -10 ? EDITOR_BACKPROGRESS : op == -12 ? EDITOR_BACKCANCEL : EDITOR_BACKCOMMIT;
            assert(editor_back(h, h->instance, h->generation, page, EDITOR_BACKSTART, id, 0));
            assert(editor_back(h, h->instance, h->generation, page, second, id, journey[i][2]/100.0));
        } else if (op == -8) {
            r->refuse = id;
            assert(editor_back(h, h->instance, h->generation, page, EDITOR_BACKCOMMIT, id, 0));
        } else if (op == -4 || op == -5 || op == -6 || op == -7 || op == -9 || op == -11) {
            int target = op == -5 || op == -11 ? 1 : op == -9 ? 2 : page;
            EditorEvent phase = op == -4 || op == -7 || op == -11 ? EDITOR_BACKPROGRESS : EDITOR_BACKCOMMIT;
            assert(!editor_back_at(h, h->instance, h->generation + (op == -6), target, phase, id,
                                   journey[i][2]/100.0, op == -4 ? h->sequence : 0));
        } else if (op >= EDITOR_BACKSTART && op <= EDITOR_OPENDRAWER) {
            EditorEvent event = (EditorEvent)op;
            assert(!editor_send(h, h->generation, page, event, NULL, id));
            assert(!editor_back(h, h->instance, h->generation, page+1, event, id, 0));
            assert(!editor_back(h, h->instance+1, h->generation, page, event, id, 0));
            assert(!editor_back(h, h->instance, h->generation+1, page, event, id, 0));
            assert(!editor_back(h, h->instance, h->generation, page, event, id ? 0 : 1, 0));
            assert(!editor_back(h, h->instance, h->generation, page, event, id, NAN));
            assert(editor_back_at(h, h->instance, h->generation, page, event, id,
                                  journey[i][2]/100.0, h->sequence + 1));
        } else if (op != -1) {
            assert(editor_send(h, h->generation, 0, (EditorEvent)op, NULL, 0));
        }
        assert(basis_tick(h) == (op != -8));
        assert(!r->moving && !r->refuse);
        assert(h->sequence == (uint32_t)basis_stat(h->instance, BASIS_INPUTS));
        assert(h->base == (uint32_t)basis_stat(h->instance, BASIS_COMMITS));
        EditorNavigation *nav = &h->navigation;
        if (nav->page) {
            const uint16_t text[] = {0x884c, '1', 0xb7, '5'};
            assert(nav->units == 4 && !memcmp(nav->text, editing ? replacement : text, sizeof text));
            assert(!editor_send(h, h->generation, 0, EDITOR_ACTIVATE, NULL, 0));
        }
        if (nav->drawer) {
            assert(!editor_back(h, h->instance, h->generation, nav->page, EDITOR_BACKSTART, 99, 0));
            assert(!editor_back(h, h->instance, h->generation, nav->drawer, EDITOR_OPENDRAWER, 0, 0));
        }
        printf("%s frame cap=%d step=%zu op=%d calls=%d mask=%d flags=%d page=%d,%d,%.0f,%.0f,%d",
               group, capability, i, op, r->calls, r->mask, h->toolbar,
               nav->page, nav->transaction, nav->progress * 100, r->translation, nav->units);
        if (modal) printf(" drawer=%d,%.0f", nav->drawer, r->drawer_y);
        printf(" feedback=%d offset=%.0f", r->feedback, r->offset);
        if (editing) {
            int row = EDITOR_ROW + edited_index * EDITOR_STRIDE;
            assert(h->editors.rows[edited_index].key == 3 && h->editors.rows[1].key == 2);
            assert(basis_stat(h->instance, row+EDITOR_TAG) == h->editors.rows[edited_index].tag);
            const EditorValue *v = &r->edit;
            int fields[] = {v->version, v->start, v->end, v->marked_start, v->marked_end, v->focused, v->units};
            for (int j = EDITOR_VERSION; j < EDITOR_TEXT; ++j)
                assert(basis_stat(h->instance, row+j) == fields[j-EDITOR_VERSION]);
            for (int j = 0; j < v->units; ++j)
                assert(basis_stat(h->instance, row+EDITOR_TEXT+j) == v->text[j]);
            int key = h->editors.rows[0].key;
            for (int j = 0; j < h->editors.count; ++j) {
                key = h->editors.rows[j].key;
                if (r->boxes[key].y+r->boxes[key].height > r->offset) break;
            }
            printf(" anchor=%d,%.0f edit=%.0f", key, r->offset-r->boxes[key].y, r->boxes[3].y);
            for (int j = 0; j < EDITOR_TEXT+4; ++j) printf(",%d", basis_stat(h->instance, row+j));
        }
        printf(" row=");
        for (int j = 0; j < EDITOR_TEXT; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, EDITOR_ROW+j));
        printf(" work=");
        for (int j = 0; j <= (modal ? EDITOR_DRAWER_SCOPE_GEN : EDITOR_LIST_SCOPE_GEN); ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, j));
        printf(" native=%d,%d,%d,0\n", measured, r->layouts, r->writes);
    }
}

// Reuse the ordinary article ABI for both initial and replacement hosts.
// Keep the accepted control snapshot separate from refused candidates.
typedef struct {
    BasisHost host;
    int reject, refused, feedback;
    EditorValue first;
} Recovery;

static int receive(void *context, const EditorBatch *batch) {
    Recovery *r = context;
    if (r->reject) {
        ++r->refused;
        return 0;
    }
    if (!r->host.base) {
        assert(batch->order.rows[0].key == 1 && batch->changes[0].has_value);
        r->first = batch->changes[0].value;
    }
    return 1;
}

static void pulse(void *context) {
    ++((Recovery *)context)->feedback;
}

static void publication(Recovery *r, int result) {
    if (result == 1) {
        assert(basis_tick(&r->host));
    } else if (result == -1) {
        r->reject = 1;
        assert(!basis_tick(&r->host) && r->refused == 1);
    } else {
        assert(result == 0 || result == 2);
    }
}

static int gesture(BasisHost *h, EditorEvent kind) {
    return editor_back(h, h->instance, h->generation, 1, kind, 1,
                       kind == EDITOR_BACKPROGRESS ? .5 : 0);
}

static void handover(void) {
    for (size_t i = 0; i < sizeof n1_handover / sizeof *n1_handover; ++i) {
        measured = retired = 0;
        const int op = n1_handover[i][0], old = n1_handover[i][1], middle = n1_handover[i][2];
        Recovery a = {.host = {.measure = no_plain, .rich = measure, .release = release,
                               .apply_editors = receive, .feedback = pulse}}, b = a, c = a;
        a.host.context = &a;
        b.host.context = &b;
        c.host.context = &c;
        BasisHost *h = &a.host;
        assert(basis_open(h, 390, 844, 2) && basis_tick(h));
        assert(editor_send(h, h->generation, 0, EDITOR_ACTIVATE, NULL, 0));
        if (op != EDITOR_ACTIVATE) assert(basis_tick(h) && h->navigation.page == 1);
        int instance = h->instance;
        int owner = basis_stat(instance, EDITOR_PAGE_SCOPE_INDEX);
        int gen = basis_stat(instance, EDITOR_PAGE_SCOPE_GEN);
        if (op >= EDITOR_BACKSTART) {
            assert(gesture(h, EDITOR_BACKSTART));
            if (op == 20) {
                EditorValue edit = {1, 1, 1, -1, -1, 1, 1, {0x597d}};
                assert(editor_send(h, h->generation, h->editors.rows[0].tag, EDITOR_SNAPSHOT, &edit, 0));
                assert(gesture(h, EDITOR_BACKPROGRESS));
            } else if (op != EDITOR_BACKSTART) {
                assert(gesture(h, (EditorEvent)op));
            }
        }
        publication(&a, old);
        assert(basis_replace(h, &b.host, 390, 844, 2) && !gesture(&b.host, EDITOR_BACKSTART));
        if (middle) {
            publication(&b, middle);
            assert(basis_replace(&b.host, &c.host, 390, 844, 2) && !gesture(&c.host, EDITOR_BACKSTART));
        }
        Recovery *live = middle ? &c : &b;
        h = &live->host;
        assert(basis_tick(h) && basis_tick(h) && h->base == 1 && h->instance == instance);
        const int page = h->navigation.page;
        if (page) {
            const uint16_t text[] = {0x884c, '1', 0xb7, '5'};
            assert(h->navigation.units == 4 && !memcmp(h->navigation.text, text, sizeof text));
            assert(!h->navigation.transaction && !h->navigation.progress);
            assert(owner >= 0 && owner == basis_stat(instance, EDITOR_PAGE_SCOPE_INDEX));
            assert(gen == basis_stat(instance, EDITOR_PAGE_SCOPE_GEN));
            assert(gesture(h, EDITOR_BACKSTART) && basis_tick(h));
        } else {
            assert(!gesture(h, EDITOR_BACKSTART));
        }
        if (op == 20)
            assert(live->first.units == 1 && live->first.text[0] == 0x597d &&
                   live->first.focused && live->first.start == 1 && live->first.end == 1);
        int tx = h->navigation.transaction;
        int mounts = basis_stat(instance, EDITOR_PAGE_MOUNTS);
        int disposals = basis_stat(instance, EDITOR_PAGE_DISPOSALS);
        int closes = basis_stat(instance, EDITOR_CLOSES);
        assert(basis_close(h) && measured == retired && !h->navigation.page);
        printf("N1 handover case=%zu input=%d,%d,%d page=%d tx=%d edit=%d mounts=%d closes=%d "
               "disposals=%d feedback=%d clean=1\n", i, op, old, middle, page, tx,
               live->first.version, mounts, closes, disposals, a.feedback + b.feedback + c.feedback);
    }
}

// The C host reserves a sequence for events from the last published
// control even while the next frame is applying. A stale opener must drain
// without reopening or preventing subsequent events from reaching the app.
static void drawer_callback(void) {
    measured = retired = 0;
    ArticleReplay r = {.width = 390, .host = {.context = &r, .measure = no_plain, .rich = measure,
        .release = release, .apply_editors = apply_article, .feedback = haptic}, .during_open = 1};
    BasisHost *h = &r.host;
    assert(basis_open(h, 390, 844, 2));
    assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0) && basis_tick(h));
    assert(editor_send(h, h->generation, 0, EDITOR_ACTIVATE, NULL, 0) && basis_tick(h));
    assert(editor_back(h, h->instance, h->generation, 1, EDITOR_OPENDRAWER, 0, 0));
    assert(basis_tick(h) && !r.during_open && h->sequence == 3);
    assert(basis_tick(h) && h->base == 3 && h->navigation.drawer == 2);
    assert(editor_back(h, h->instance, h->generation, 2, EDITOR_BACKSTART, 1, 0));
    assert(editor_back(h, h->instance, h->generation, 2, EDITOR_BACKCOMMIT, 1, 0));
    assert(basis_tick(h) && h->navigation.page == 1 && !h->navigation.drawer && r.feedback == 1);
    assert(basis_stat(h->instance, BASIS_INPUTS) == 5 && basis_stat(h->instance, EDITOR_PAGE_MOUNTS) == 2);
    assert(basis_close(h) && retired == measured);
    puts("Drawer submit callback inputs=5 mounts=2 closes=1 clean=1");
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
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n1, sizeof n1 / sizeof *n1);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n2, sizeof n2 / sizeof *n2);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n3, sizeof n3 / sizeof *n3);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n4, sizeof n4 / sizeof *n4);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n4_half, sizeof n4_half / sizeof *n4_half);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n4_refused, sizeof n4_refused / sizeof *n4_refused);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n4_replace, sizeof n4_replace / sizeof *n4_replace);
    for (int cap = 0; cap < 2; ++cap) navigate(cap, n4_repeat, sizeof n4_repeat / sizeof *n4_repeat);
    handover();
    drawer_callback();
    puts("Standalone article rows=32 image=288x96 edits=1 actions=1 clean=1");
}
