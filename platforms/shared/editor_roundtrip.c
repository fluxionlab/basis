#include "basis.h"
#include "editor_journey.h"
#include "editor_replay.h"
#include "wire.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
    EditorIdentity id;
    EditorBox box;
    EditorValue value;
    int32_t identity[6];
} Control;

typedef struct {
    BasisHost host;
    EditorBox column;
    EditorToolbar toolbar;
    PublicationInput input;
    int scale;
    Control *order[EDITOR_ROWS];
    int reject, calls, boxes, writes, measured, live, created, layouts, updates;
    int texts, selections, retired;
    int sizes[32], during_removal;
    int resources[32], candidate, drawing, freed;
    int reused, peak;
    double offset;
    unsigned events, invalid, commands, rejected;
} Window;

static BasisShape unexpected(void *context, const uint16_t *text, int32_t units, double size) {
    (void)text; (void)units; (void)size;
    ((Window *)context)->measured++;
    return (BasisShape){0};
}

static void no_release(void *context, int32_t id) {
    (void)context; (void)id;
    abort();
}

static int apply(void *context, const EditorBatch *batch) {
    Window *w = context;
    assert(batch->order.count >= 0 && batch->order.count <= EDITOR_ROWS);
    if (w->during_removal && batch->toolbar.changed && !batch->toolbar.flags) {
        assert(editor_send(&w->host, w->host.generation, 0, EDITOR_FONTSCALE, NULL, 1250));
        w->during_removal = 0;
    }
    w->candidate = batch->toolbar.paragraph;
    if (batch->toolbar.paragraph) {
        int id = batch->toolbar.paragraph;
        assert(id > 0 && id <= w->measured && w->sizes[id] == batch->toolbar.permille);
    }
    if (w->reject) {
        if (batch->toolbar.changed || batch->picture.changed) return 0;
        if (w->host.windowed && !batch->reordered) {
            assert(batch->correct_offset && batch->offset == 170 && w->offset == 120);
            assert(!batch->reordered && batch->column.content_height == w->column.content_height + 50);
            int scale = w->scale ? w->scale : 2;
            for (int i = 0; i < w->live; ++i) {
                assert(batch->order.rows[i].tag == w->order[i]->id.tag);
                assert(lround(batch->changes[i].box.y * scale) == lround(w->order[i]->box.y * scale) + 50 * scale);
            }
        }
        return 0;
    }
    if (batch->toolbar.changed) w->toolbar = batch->toolbar;
    if (batch->column.changed) {
        w->column = batch->column;
        ++w->layouts;
    }
    if (editor_offset_applies(&w->host, batch))
        w->offset = batch->offset;
    Control *next[EDITOR_ROWS] = {0};
    Control *available[EDITOR_ROWS];
    int count = 0;
    if (w->host.windowed) {
        for (int j = 0; j < w->host.editors.count; ++j) {
            int retained = 0;
            for (int i = 0; i < batch->order.count; ++i)
                if (batch->order.rows[i].tag == w->order[j]->id.tag) retained = 1;
            if (!retained) {
                available[count++] = w->order[j];
                w->order[j] = NULL;
            }
        }
    }
    for (int i = 0; i < batch->order.count; ++i) {
        EditorIdentity id = batch->order.rows[i];
        for (int j = 0; j < w->host.editors.count; ++j) {
            if (w->order[j] && w->order[j]->id.tag == id.tag) {
                next[i] = w->order[j];
                w->order[j] = NULL;
            }
        }
        int fresh = !next[i];
        if (fresh && count) {
            next[i] = available[--count];
            assert(next[i]->id.tag != id.tag);
            *next[i] = (Control){.id = id};
            ++w->reused;
        } else if (fresh) {
            next[i] = calloc(1, sizeof(Control));
            ++w->live;
            ++w->created;
            if (w->live > w->peak) w->peak = w->live;
            assert(next[i] && w->live <= 2 * EDITOR_ROWS);
            next[i]->id = id;
        }
        assert(next[i]->id.key == id.key);
        const EditorChange *update = &batch->changes[i];
        if (update->box.changed) {
            next[i]->box = update->box;
            ++w->layouts;
        }
        if (editor_value_applies(update, fresh ? NULL : &next[i]->value)) {
            if (!fresh) {
                w->texts += !!editor_text_differs(&next[i]->value, &update->value);
                w->selections += editor_selection_differs(&next[i]->value, &update->value);
            }
            next[i]->value = update->value;
            ++w->updates;
        }
    }
    for (int i = 0; i < w->host.editors.count; ++i) {
        if (w->order[i]) {
            free(w->order[i]);
            --w->live;
        }
    }
    while (count) {
        free(available[--count]);
        --w->live;
    }
    memcpy(w->order, next, sizeof next);
    return 1;
}

static int submit(void *context, const uint8_t *p, int32_t length) {
    Window *w = context;
    ++w->calls;
    EditorBatch batch;
    assert(editor_decode(&w->host, p, length, &batch));
    uint8_t *bad = malloc((size_t)length);
    assert(bad);
    for (uint32_t pos = 32; pos < (uint32_t)length; pos += word(p+pos+4)) {
        uint32_t op = word(p+pos);
        w->commands |= 1u << op;
        if (op == EDITOR_BOX) ++w->boxes;
        if (op == EDITOR_VALUE) ++w->writes;
        memcpy(bad, p, (size_t)length);
        // An empty order has no key/tag field. Damage its length instead.
        int offset = op == EDITOR_VALUE ? 20 : (word(p+pos+4) == 8 ? 4 : 12);
        memset(bad + pos + offset, 0xff, 4);
        assert(!editor_decode(&w->host, bad, length, &batch));
        if (op == EDITOR_TOOLBAR && word(p+pos+4) == 64) {
            for (int field = 56; field <= 60; field += 4) {
                for (int fill = 0; fill <= 255; fill += 255) {
                    memcpy(bad, p, (size_t)length);
                    memset(bad + pos + field, fill, 4);
                    assert(!editor_decode(&w->host, bad, length, &batch));
                }
            }
        }
        if (op == EDITOR_BOX) {
            for (int axis = 32; axis <= 40; axis += 8) {
                memcpy(bad, p, (size_t)length);
                memset(bad + pos + axis, 0, 8);
                assert(!editor_decode(&w->host, bad, length, &batch));
            }
        }
        w->rejected |= 1u << op;
    }
    free(bad);
    return basis_commit(context, p, length);
}

static EditorValue snapshot(int action) {
    EditorValue v = {.marked_start = -1, .marked_end = -1, .focused = action != 0};
    switch (action) {
    case 0: case 1: v.version = action; break;
    case 2:
        v.version = 2;
        v.text[0] = 'n';
        v.text[1] = 'i';
        v.marked_start = 0;
        v.marked_end = v.units = 2;
        break;
    case 4:
        v.version = 3;
        v.text[0] = 0x4f60;
        v.units = 1;
        break;
    default: abort();
    }
    v.start = v.end = v.units;
    return v;
}

static void send_action(Window *w, Control *b, int action) {
    BasisHost *h = &w->host;
    uint32_t g = h->generation;
    int tag = b->id.tag;
    EditorEvent kind = action == 3 ? EDITOR_MOVE : EDITOR_SNAPSHOT;
    EditorValue edit = snapshot(action == 3 ? 0 : action);
    const EditorValue *value = action == 3 ? NULL : &edit;
    assert(!editor_send(h, g-1, tag, kind, value, 0));
    assert(!editor_send(h, g, 0, kind, value, 0));
    if (value) {
        EditorValue bad = edit;
        bad.end = -1;
        assert(!editor_send(h, g, tag, kind, &bad, 0));
        b->value = edit;
    } else {
        assert(!editor_send(h, g, tag, kind, NULL, h->editors.count));
    }
    w->invalid |= 1u << kind;
    assert(editor_send(h, g, tag, kind, value, 0));
    w->events |= 1u << kind;
}

static void check_control(BasisHost *h, Control *c, int offset) {
    int fresh = !c->identity[EDITOR_KEY];
    assert(c->id.key == basis_stat(h->instance, offset + EDITOR_KEY));
    assert(c->id.tag == basis_stat(h->instance, offset + EDITOR_TAG));
    for (int j = EDITOR_KEY; j <= EDITOR_NODE_GEN; ++j) {
        int32_t actual = basis_stat(h->instance, offset + j);
        if (fresh) c->identity[j] = actual;
        assert(actual >= 0 && actual == c->identity[j]);
    }
    EditorValue *v = &c->value;
    int32_t expected[] = {v->version, v->start, v->end, v->marked_start, v->marked_end, v->focused, v->units};
    for (int j = EDITOR_VERSION; j <= EDITOR_LENGTH; ++j)
        assert(basis_stat(h->instance, offset + j) == expected[j-EDITOR_VERSION]);
    for (int j = 0; j < v->units; ++j)
        assert(basis_stat(h->instance, offset + EDITOR_TEXT + j) == v->text[j]);
}

static void replay(int path) {
    Window w = {0};
    BasisHost *h = &w.host;
    h->context = &w;
    h->measure = unexpected;
    h->release = no_release;
    h->apply_editors = apply;
    h->submit = submit;
    assert(basis_open(h, 320, 120, 2));
    Control *original[3] = {0};
    for (int step = 0; step < (int)(sizeof e1 / sizeof e1[0]); ++step) {
        int action = e1[step][path == 1];
        w.reject = action == 3;
        w.calls = w.boxes = w.writes = 0;
        if (action) send_action(&w, original[1], action);
        assert(basis_tick(h) == !w.reject);
        assert(w.calls <= 1 && w.live == 3 && h->editors.count == 3);
        assert(w.column.x == 0 && w.column.y == 0 && w.column.width == 320 &&
               w.column.height == 120 && w.column.content_width == 320 && w.column.content_height == 144);
        if (!step) memcpy(original, w.order, sizeof original);
        int32_t keys[3];
        for (int i = 0; i < 3; ++i) {
            int offset = EDITOR_ROW + i*EDITOR_STRIDE;
            keys[i] = basis_stat(h->instance, offset + EDITOR_KEY);
            assert(keys[i] >= 'A' && keys[i] <= 'C');
            Control *c = original[keys[i] - 'A'];
            assert(c->id.key == keys[i] && c->id.tag == basis_stat(h->instance, offset + EDITOR_TAG));
            check_control(h, c, offset);
            EditorValue *v = &c->value;
            if (keys[i] != 'B') assert(!v->focused && v->units == 1 && v->text[0] == keys[i]);
            Control *shown = w.order[i];
            assert(shown->id.key >= 'A' && shown->id.key <= 'C' && shown == original[shown->id.key - 'A']);
            assert(h->editors.rows[i].tag == shown->id.tag && h->editors.rows[i].key == shown->id.key);
            assert(shown->box.x == 0 && shown->box.y == i*48 && shown->box.width == 320 && shown->box.height == 48);
        }
        EditorValue *edit = &original[1]->value;
        printf("E1 path=%d step=%d action=%d keys=%d,%d,%d shown=%d,%d,%d base=%u edit=%d,%d,%d,%d,%d,%d,",
               path, step, action, keys[0], keys[1], keys[2], w.order[0]->id.key, w.order[1]->id.key,
               w.order[2]->id.key, h->base, edit->version, edit->start, edit->end, edit->marked_start,
               edit->marked_end, edit->focused);
        for (int i = 0; i < edit->units; ++i) printf("%s%u", i ? "," : "", (unsigned)edit->text[i]);
        printf(" work=%d,%d,%d,%d,%d,%d stats=", w.calls, w.boxes, w.writes, w.measured, w.layouts, w.updates);
        for (int i = 0; i <= EDITOR_RETRY; ++i) printf("%s%d", i ? "," : "", basis_stat(h->instance, i));
        puts("");
        if (path == 2 && w.reject) break;
    }
    assert(basis_close(h) && basis_stat(h->instance, BASIS_SCOPES) == -1);
    for (int i = 0; i < 3; ++i) {
        free(w.order[i]);
        w.order[i] = NULL;
        --w.live;
    }
    assert(!w.live && !h->editors.count && !h->generation && !editor_send(h, 0, 1, EDITOR_MOVE, NULL, 0));
    printf("E1Close path=%d events=%u invalid=%u commands=%u rejected=%u clean=1\n",
           path, w.events, w.invalid, w.commands, w.rejected);
}

static void batch_replay(int path) {
    Window w = {0};
    BasisHost *h = &w.host;
    h->context = &w;
    h->measure = unexpected;
    h->release = no_release;
    h->apply_editors = apply;
    h->submit = submit;
    int refresh = path >= 5 && path < 10 ? overlap[path-5] : 0;
    int supply = path >= 10 ? repair[path-10][0] : 0;
    int timing = path >= 10 ? repair[path-10][1] : 0;
    int branch = refresh == 24 || supply == 44;
    assert(basis_editor_fixture(0, !path || refresh || timing ? 0 : path == 4 ? 3 : 1));
    assert(basis_open(h, 320, 120, 2));
    if (branch) assert(basis_editor_fixture(h->instance, 26));
    const char *track = timing ? "KE3" : refresh ? "KE2" : path ? "E4" : "E2";
    int count = refresh ? 10 : !path ? (int)(sizeof e2 / sizeof *e2) :
        path <= 2 ? (int)(sizeof e4 / sizeof *e4) : 1;
    int repair_steps[9] = {0, 1, 2};
    if (timing == 5) {
        memcpy(repair_steps, e2, 6*sizeof(int));
        repair_steps[6] = 50;
        repair_steps[7] = 11;
        count = 9;
    } else if (timing) {
        count = 3;
        repair_steps[count++] = supply;
        if (timing == 2) repair_steps[count++] = 4;
        if (timing == 3) repair_steps[count++] = 46;
        repair_steps[count++] = timing != 4 ? 47 : branch ? 49 : 48;
        repair_steps[count++] = 0;
    }
    int initial_b = 0;
    uintptr_t control_address[128] = {0};
    for (int step = 0; step < count; ++step) {
        int action;
        if (timing) action = repair_steps[step];
        else if (refresh) action = step < 6 ? e2[step] : step == 6 ? refresh : step == 8 ? refresh+10 : 0;
        else action = path ? e4[step] : e2[step];
        w.reject = action == 3;
        w.calls = 0;
        if (action == 18) {
            EditorValue late = snapshot(4);
            late.text[0] = 0x65e7;
            assert(!editor_send(h, h->generation, initial_b, EDITOR_SNAPSHOT, &late, 0));
        } else if (action && action <= 4) {
            send_action(&w, w.order[branch && action != 3 ? 3 : 1], action);
        } else if (action) {
            assert(basis_editor_fixture(h->instance, action));
        }
        if (refresh && (step == 6 || step == 8))
            send_action(&w, w.order[branch ? 3 : 0], 4);
        if (timing && action == supply && timing != 2)
            send_action(&w, w.order[timing == 5 ? 0 : branch ? 3 : 1], 4);
        int refused = (action >= 41 && action <= 46) || action == 50;
        assert(basis_tick(h) == (!w.reject && !refused && action != 14));
        assert(w.calls <= 1 && w.live == h->editors.count);
        assert(w.live == basis_stat(h->instance, EDITOR_COUNT));
        assert(w.created == basis_stat(h->instance, EDITOR_MOUNTS));
        assert(w.created - w.live == basis_stat(h->instance, EDITOR_DISPOSALS));
        if (!path && !step) initial_b = w.order[1]->id.tag;
        assert(w.column.x == 0 && w.column.y == 0 && w.column.width == 320 &&
               w.column.height == 120 && w.column.content_height == 48*w.live &&
               w.column.content_width == (w.live ? 320 : 0));
        printf("%s path=%d step=%d action=%d keys=", track, path, step, action);
        for (int i = 0; i < w.live; ++i) {
            int offset = EDITOR_ROW + i*EDITOR_STRIDE;
            int key = basis_stat(h->instance, offset + EDITOR_KEY);
            int j = 0;
            while (j < w.live && w.order[j]->id.key != key) ++j;
            assert(j < w.live);
            assert(key > 0 && key < 128);
            uintptr_t address = (uintptr_t)w.order[j];
            assert(!control_address[key] || control_address[key] == address);
            control_address[key] = address;
            check_control(h, w.order[j], offset);
            printf("%s%d", i ? "," : "", key);
        }
        if (action == 16) memset(control_address, 0, sizeof control_address);
        printf(" shown=");
        for (int i = 0; i < w.live; ++i) {
            Control *c = w.order[i];
            assert(c->id.key == h->editors.rows[i].key && c->id.tag == h->editors.rows[i].tag);
            assert(c->box.x == 0 && c->box.y == 48*i && c->box.width == 320 && c->box.height == 48);
            EditorValue *v = &c->value;
            printf("%s%d:%d:", i ? "/" : "", c->id.key, c->id.tag);
            for (int j = 0; j < v->units; ++j) printf("%s%u", j ? "," : "", (unsigned)v->text[j]);
            printf(":%d,%d,%d,%d,%d,%d", v->version, v->start, v->end,
                   v->marked_start, v->marked_end, v->focused);
        }
        printf(" content=%.0f,%.0f work=%d,%d,%d,%d stats=", w.column.content_width,
               w.column.content_height, w.calls, w.measured, w.layouts, w.updates);
        for (int i = 0; i < EDITOR_PENDING_WRITES; ++i) printf("%s%d", i ? "," : "", basis_stat(h->instance, i));
        puts("");
    }
    if (path == 3) {
        assert(basis_editor_fixture(h->instance, 17));
        assert(basis_stat(h->instance, BASIS_PENDING) == 1);
    }
    if (path == 4) assert(basis_editor_fixture(h->instance, 20));
    int mounts = basis_stat(h->instance, EDITOR_MOUNTS);
    int batches = basis_stat(h->instance, EDITOR_BATCHES);
    int live = w.live;
    assert(basis_close(h) && basis_stat(h->instance, BASIS_SCOPES) == -1);
    for (int i = 0; i < live; ++i) {
        free(w.order[i]);
        --w.live;
    }
    assert(!w.live && !h->editors.count && !h->generation);
    printf("%sClose path=%d mounts=%d batches=%d clean=1\n", track, path, mounts, batches);
}

static int inject_before_write(void *context, const EditorBatch *batch) {
    Window *w = context;
    assert(batch->changes[0].has_value);
    send_action(w, w->order[0], 4);
    assert(!basis_tick(&w->host));
    return apply(context, batch);
}

static void inflight_refresh(void) {
    Window w = {0};
    BasisHost *h = &w.host;
    h->context = &w;
    h->measure = unexpected;
    h->release = no_release;
    h->apply_editors = apply;
    h->submit = submit;
    assert(basis_open(h, 320, 120, 2) && basis_tick(h));
    Control *b = w.order[1];
    send_action(&w, b, 1);
    send_action(&w, b, 3);
    assert(basis_tick(h) && w.order[0] == b);
    check_control(h, b, EDITOR_ROW);
    int before = w.updates;
    assert(basis_editor_fixture(h->instance, 6));
    h->apply_editors = inject_before_write;
    assert(basis_tick(h) && basis_stat(h->instance, BASIS_QUEUED) == 1);
    assert(b->value.text[0] == 0x4f60 && b->value.units == 1);
    h->apply_editors = apply;
    assert(basis_tick(h) && basis_stat(h->instance, BASIS_QUEUED) == 0);
    assert(w.order[0] == b && w.updates == before && b->value.version == 3);
    check_control(h, b, EDITOR_ROW);
    assert(basis_close(h));
    for (int i = 0; i < w.live; ++i) free(w.order[i]);
    puts("KE2Submit late=1 writes=0 clean=1");
}

static void prepare_window(Window *w) {
    w->host.context = w;
    w->host.measure = unexpected;
    w->host.release = no_release;
    w->host.apply_editors = apply;
    w->host.submit = submit;
}

static void release_controls(Window *w) {
    int live = w->live;
    for (int i = 0; i < live; ++i) {
        free(w->order[i]);
        w->order[i] = NULL;
        --w->live;
    }
    assert(!w->live);
}

static void input_replay(int path) {
    Window initial = {0}, next = {0}, *w = &initial;
    prepare_window(&initial);
    prepare_window(&next);
    assert(basis_open(&initial.host, 320, 120, 2));
    int step = 0;
    Control *original[3] = {0};
    int32_t identities[3][6] = {{0}};
    for (size_t k = 0; k < sizeof e3 / sizeof *e3; ++k) {
        if (e3[k][0] != path) continue;
        int action = e3[k][1], accepted = 1;
        if (action == 80) {
            assert(basis_replace(&initial.host, &next.host, 320, 120, 2));
            release_controls(&initial);
            w = &next;
        } else if (action >= 70) {
            accepted = basis_editor_fixture(w->host.instance, action);
        } else if (action) {
            assert(action > 0 && (size_t)action < sizeof e3_samples / sizeof *e3_samples);
            const EditorValue *v = &e3_samples[action];
            assert(v->version > 0);
            Control *b = w->order[1];
            BasisHost *source = action == 66 ? &initial.host : &w->host;
            accepted = editor_send(source, source->generation, b->id.tag, EDITOR_SNAPSHOT, v, 0);
            if (action == 66)
                assert(!editor_send(&w->host, source->generation, b->id.tag, EDITOR_SNAPSHOT, v, 0));
            if (accepted && v->version > b->value.version) b->value = *v;
        }
        BasisHost *h = &w->host;
        w->calls = 0;
        assert(basis_tick(h) && w->calls <= 1 && w->live == 3 && w->created == 3);
        assert(h->editors.count == 3 && w->column.content_width == 320 && w->column.content_height == 144);
        if (!step || action == 80) memcpy(original, w->order, sizeof original);
        for (int i = 0; i < 3; ++i) {
            Control *c = w->order[i];
            assert(original[i] == c && c->id.key == 'A' + i && c->id.tag == i+1);
            assert(h->editors.rows[i].key == c->id.key && h->editors.rows[i].tag == c->id.tag);
            assert(c->box.x == 0 && c->box.y == 48*i && c->box.width == 320 && c->box.height == 48);
            check_control(h, c, EDITOR_ROW + i*EDITOR_STRIDE);
            if (!step) memcpy(identities[i], c->identity, sizeof c->identity);
            assert(!memcmp(identities[i], c->identity, sizeof c->identity));
            if (i != 1) assert(!c->value.focused && c->value.units == 1 && c->value.text[0] == c->id.key);
        }
        EditorValue *v = &w->order[1]->value;
        printf("E3 path=%d step=%d action=%d accepted=%d edit=%d,%d,%d,%d,%d,%d,",
               path, step++, action, accepted, v->version, v->start, v->end,
               v->marked_start, v->marked_end, v->focused);
        for (int i = 0; i < v->units; ++i) printf("%s%u", i ? "," : "", (unsigned)v->text[i]);
        printf(" work=%d,%d,%d,%d,%d,%d stats=", w->calls, w->measured, w->layouts, w->updates,
               w->texts, w->selections);
        for (int i = 0; i < EDITOR_STATS; ++i)
            printf("%s%d", i ? "," : "", basis_stat(h->instance, i));
        puts("");
    }
    assert(step && basis_close(&w->host) && basis_stat(w->host.instance, BASIS_SCOPES) == -1);
    assert(!w->host.editors.count && !w->host.generation);
    release_controls(w);
    assert(!initial.live && !next.live);
    printf("E3Close path=%d clean=1\n", path);
}

static void invalid_input(void) {
    Window w = {0};
    prepare_window(&w);
    BasisHost *h = &w.host;
    assert(basis_open(h, 320, 120, 2) && basis_tick(h));
    Control *b = w.order[1];
    for (int i = 0; i < 12; ++i) {
        EditorValue v = e3_samples[60];
        EditorEvent event = EDITOR_SNAPSHOT;
        switch (i) {
        case 0: event = (EditorEvent)99; break;
        case 1: v.units = EDITOR_UNITS+1; break;
        case 2: v.version = 0; break;
        case 3: v.start = -1; break;
        case 4: v.start = 5; break;
        case 5: v.end = 3; break;
        case 6: v.end = 5; break;
        case 7: v.marked_start = 0; break;
        case 8: v.marked_end = 0; break;
        case 9: v.focused = 2; break;
        case 10: v.text[0] = 0xdc00; v.text[1] = 0; break;
        case 11: v.text[2] = 0xd800; v.text[3] = 0; break;
        default: abort();
        }
        assert(!editor_send(h, h->generation, b->id.tag, event, &v, 0));
    }
    assert(!h->sequence && !basis_stat(h->instance, BASIS_INPUTS));
    b->value = e3_samples[60];
    assert(editor_send(h, h->generation, b->id.tag, EDITOR_SNAPSHOT, &b->value, 0));
    assert(basis_tick(h) && h->sequence == 1 && w.calls == 1);
    check_control(h, b, EDITOR_ROW + EDITOR_STRIDE);
    assert(basis_close(h));
    release_controls(&w);
    puts("E3Invalid refused=12 clean=1");
}

static void window_replay(int n, const char *name, const int *actions, size_t count) {
    Window initial = {0}, next = {0}, *w = &initial;
    BasisHost *h = &w->host;
    prepare_window(w);
    uint32_t previous = 0;
    assert(basis_editor_fixture(0, actions == w2_width ? -n : n));
    assert(basis_open(h, 320, 120, 2));
    assert(!editor_scroll(h, h->generation, 0));
    int old = 0, editing = actions == w4_head || actions == w3_commit || actions == w3_cancel || actions == w3_refusal;
    for (size_t step = 0; step < count; ++step) {
        int action = actions[step];
        if (action == -15) {
            previous = h->generation;
            assert(w->order[1]->id.key == 2);
            old = w->order[1]->id.tag;
            prepare_window(&next);
            assert(basis_replace(h, &next.host, 320, 120, 2));
            assert(!editor_scroll(h, previous, 0));
            release_controls(w);
            w = &next;
            h = &w->host;
            assert(!h->base && h->generation != previous);
        }
        w->reject = actions == w4_head && action == -101;
        int reused = w->reused;
        w->calls = 0;
        WindowInput input = window_input(action);
        if (input.duplicate) assert(basis_editor_fixture(h->instance, 109));
        if (input.duplicate && input.scroll >= 0 && !input.edit) {
            assert(w->order[1]->id.key == 2);
            old = w->order[1]->id.tag;
        }
        if (input.edit) {
            Control *row = NULL;
            for (int i = 0; i < w->live; ++i)
                if (w->order[i]->id.key == (action == -13 ? 3 : 2)) row = w->order[i];
            assert(row);
            if (input.edit == -4) old = row->id.tag;
            EditorValue v = row->value;
            if (input.edit == -5) v = snapshot(2);
            if (input.edit == -6) v = snapshot(4);
            if (input.edit == -7) v = snapshot(1);
            v.focused = input.edit != -8;
            v.version = row->value.version + 1;
            int tag = row->id.tag;
            EditorValue bad = v;
            bad.end = -1;
            assert(!editor_send(h, h->generation, tag, EDITOR_SNAPSHOT, &bad, 0));
            w->invalid |= 1u << EDITOR_SNAPSHOT;
            row->value = v;
            assert(editor_send(h, h->generation, tag, EDITOR_SNAPSHOT, &v, 0));
            w->events |= 1u << EDITOR_SNAPSHOT;
        }
        if (input.scroll >= 0 || input.scroll == -3) {
            assert(!editor_scroll(h, h->generation - 1, 0));
            assert(!editor_scroll(h, h->generation, -1));
            assert(!editor_scroll(h, h->generation, NAN));
            assert(!editor_scroll(h, h->generation, INFINITY));
            w->invalid |= 1u << EDITOR_SCROLL;
            w->offset = input.scroll == -3 ? w->column.content_height - 120 : input.scroll / 2.0;
            assert(editor_scroll(h, h->generation, w->offset));
            w->events |= 1u << EDITOR_SCROLL;
            if (action == -14) {
                Control *row = w->order[1];
                assert(row->id.key == 3 && row->id.tag == old && row->value.focused);
                row->value = snapshot(4);
                row->value.version = 2;
                row->value.text[0] = 0x65b0;
                assert(editor_send(h, h->generation, old, EDITOR_SNAPSHOT, &row->value, 0));
            }
        } else if (action == -16 || action == -2) {
            EditorValue late = snapshot(4);
            late.text[0] = 0x65e7;
            if (editing || action == -16) late.version = 99;
            if (action == -16) {
                assert(w->order[1]->id.tag == old && w->order[1]->id.key == 2);
                assert(!editor_scroll(h, previous, 0));
            }
            assert(old && !editor_send(h, action == -16 ? previous : h->generation,
                                       old, EDITOR_SNAPSHOT, &late, 0));
        } else if (action <= -101) {
            assert(basis_editor_fixture(h->instance, -action));
        } else assert(input.scroll == -1 || action == -15);
        assert(basis_tick(h) == (action != -109 && !input.duplicate && !w->reject) && w->calls <= 1 && h->windowed);
        assert((int)h->base == basis_stat(h->instance, BASIS_COMMITS));
        if (actions == w2_width && action == -103) {
            assert(w->column.content_width == 299);
        }
        assert(basis_editor_fixture(h->instance, w->reject ? 91 : 90));
        assert(w->live == h->editors.count && w->live == basis_stat(h->instance, EDITOR_COUNT));
        assert(w->column.x == 0 && w->column.y == 0 && w->column.width == 320 && w->column.height == 120);
        if (!step) old = w->order[0]->id.tag;
        printf("%s n=%d step=%zu action=%d offset=%.17g content=%.17g,%.17g rows=",
               name, n, step, action, w->offset*2, w->column.content_width*2, w->column.content_height*2);
        for (int i = 0; i < w->live; ++i) {
            Control *c = w->order[i];
            check_control(h, c, EDITOR_ROW + i*EDITOR_STRIDE);
            assert(c->id.key == h->editors.rows[i].key && c->id.tag == h->editors.rows[i].tag);
            EditorValue v = c->value;
            if (!editing)
                assert(v.units <= (actions == w1 ? 0 : 1) && !v.focused && !v.version && !v.start &&
                       !v.end && v.marked_start == -1 && v.marked_end == -1);
            assert(c->box.x == 0);
            printf("%s%d:%d:%.17g:%.17g:%.17g:%.17g", i ? "/" : "", c->id.key, c->id.tag,
                   c->box.y*2, c->box.height*2, c->box.width*2, (c->box.y-w->offset)*2);
            if (editing) {
                printf(":%d:%d:%d:%d:%d:%d:", v.version, v.start, v.end, v.marked_start, v.marked_end, v.focused);
                for (int j = 0; j < v.units; ++j) printf("%s%d", j ? "," : "", v.text[j]);
            } else if (actions != w1) printf(":%d", v.units ? v.text[0] : 0);
        }
        printf(" work=%d,%d,%d,%d,%d,%d,%d,%d stats=", w->calls, w->measured, w->layouts,
               w->updates, w->created, w->reused, w->reused-reused, w->peak);
        for (int i = 0; i < EDITOR_WINDOW_STATS; ++i)
            printf("%s%d", i ? "," : "", basis_stat(h->instance, i));
        puts("");
    }
    if (actions == w4_batch) {
        assert(basis_editor_fixture(h->instance, 127));
        assert(basis_stat(h->instance, BASIS_PENDING) == 1);
    }
    assert(basis_close(h) && !h->windowed && !h->editors.count && !h->generation);
    assert(!editor_scroll(h, 0, 0) && basis_stat(h->instance, BASIS_SCOPES) == -1);
    release_controls(w);
    printf("%sClose n=%d events=%u invalid=%u commands=%u rejected=%u clean=1\n",
           name, n, initial.events | next.events, initial.invalid | next.invalid,
           initial.commands | next.commands, initial.rejected | next.rejected);
}

// While the candidate has 1,3,4,5, key 2 is still a valid event source
// on the old screen. Its actual control follows it into the retained set.
static void rejected_move(int n) {
    Window w = {0};
    prepare_window(&w);
    BasisHost *h = &w.host;
    assert(basis_editor_fixture(0, n) && basis_open(h, 320, 120, 2) && basis_tick(h));
    Control *view = w.order[1];
    int tag = view->id.tag;
    assert(view->id.key == 2 && basis_editor_fixture(h->instance, 128));
    w.reject = 1;
    assert(!basis_tick(h) && h->base == 1 && w.live == 4 && w.order[1] == view);
    assert(basis_stat(h->instance, BASIS_NODES) == 6 && basis_stat(h->instance, EDITOR_COUNT) == 4);
    for (int i = 0; i < 4; ++i) {
        assert(w.order[i]->id.key == i + 1);
        assert(basis_stat(h->instance, EDITOR_ROW + i*EDITOR_STRIDE) == (i ? i + 2 : 1));
    }
    w.reject = 0;
    view->value = snapshot(4);
    view->value.version = 1;
    view->value.text[0] = 0x65b0;
    assert(editor_send(h, h->generation, tag, EDITOR_SNAPSHOT, &view->value, 0));
    assert(basis_tick(h) && basis_editor_fixture(h->instance, 90));
    assert(h->base == 2 && w.live == 5 && w.peak == 5 && w.created == 5);
    assert(w.order[4] == view && view->id.tag == tag && view->box.y == n * 48.25 - 48.5);
    assert(view->value.focused && view->value.units == 1 && view->value.text[0] == 0x65b0);
    check_control(h, view, EDITOR_ROW + 4*EDITOR_STRIDE);
    assert(basis_stat(h->instance, BASIS_NODES) == 7 && basis_close(h));
    release_controls(&w);
}

static void send_publication(Window *w) {
    BasisHost *h = &w->host;
    PublicationInput p = w->input;
    Control *c = w->order[1];
    int tag = c->id.tag;
    assert(c->id.key == (p.moving ? 2 : 3));
    if (p.scroll_before) assert(editor_scroll(h, h->generation, w->offset = 61));
    if (p.edit) {
        c->value = snapshot(4);
        c->value.text[0] = 0x65b0;
        c->value.focused = !p.moving;
        assert(editor_send(h, h->generation, tag, EDITOR_SNAPSHOT, &c->value, 0));
    }
    if (p.to_front) assert(editor_send(h, h->generation, tag, EDITOR_MOVE, NULL, 0));
    if (p.scroll_after) assert(editor_scroll(h, h->generation, w->offset = 61));
}

static int apply_with_input(void *context, const EditorBatch *batch) {
    Window *w = context;
    if (w->reject) assert(!apply(context, batch));
    send_publication(w);
    return !w->reject && apply(context, batch);
}

static void publication_replay(const int pair[2], int stage, int scale, int close_queued) {
    PublicationInput p = publication_input(pair);
    Window w = {.input = p, .scale = scale};
    prepare_window(&w);
    BasisHost *h = &w.host;
    assert(basis_editor_fixture(0, 32) && basis_open(h, 320, 120, scale) && basis_tick(h));
    if (!p.moving) {
        assert(editor_scroll(h, h->generation, w.offset = 120));
        send_action(&w, w.order[2], 1);
        assert(basis_tick(h));
    }
    int tag = w.order[1]->id.tag;
    uint32_t sequence = h->sequence;
    assert(basis_editor_fixture(h->instance, pair[0]));
    if (stage != DIRECT_APPLY) {
        if (stage == DURING_REFUSAL) h->apply_editors = apply_with_input;
        w.reject = 1;
        assert(!basis_tick(h));
        w.reject = 0;
    }
    if (stage == BEFORE_RETRY) send_publication(&w);
    h->apply_editors = stage == DURING_RETRY || stage == DIRECT_APPLY ? apply_with_input : apply;
    assert(basis_tick(h));
    h->apply_editors = apply;
    int stale = p.moving && stage == AFTER_RETRY;
    if (stage == AFTER_RETRY && !stale) send_publication(&w);
    int count = stale ? 0 : p.edit + p.to_front + p.scroll_before + p.scroll_after;
    assert(h->sequence - sequence == (unsigned)count);
    int queued = basis_stat(h->instance, BASIS_QUEUED);
    assert(queued == (stage < DURING_RETRY ? 0 : count));
    if (close_queued) {
        assert(queued == 1 && basis_close(h) && !h->generation && !h->editors.count);
        assert(basis_stat(h->instance, BASIS_SCOPES) == -1);
        release_controls(&w);
        return;
    }
    assert(basis_tick(h) && basis_editor_fixture(h->instance, 90));
    int scroll = p.scroll_before || p.scroll_after;
    int front = p.to_front && !stale;
    int retained = front && stage < DURING_RETRY;
    if (p.moving) {
        if (!retained) {
            EditorValue late = snapshot(4);
            late.version = 99;
            assert(!editor_send(h, h->generation, tag, EDITOR_SNAPSHOT, &late, 0));
            assert(!editor_send(h, h->generation, tag, EDITOR_MOVE, NULL, 0));
        }
        w.offset = front ? 0 : 1424;
        assert(editor_scroll(h, h->generation, w.offset) && basis_tick(h));
        assert(basis_stat(h->instance, EDITOR_REORDERS) == (front ? 2 : 1));
    } else {
        assert(w.offset == (scroll ? 61 : 170));
        assert(basis_stat(h->instance, EDITOR_FIRST) == (scroll ? 1 : 3));
        assert(w.live == 5);
        for (int i = 0; i < w.live; ++i)
            assert(w.order[i]->id.key == (scroll ? (i ? i : 33) : i + 2));
    }
    Control *target = w.order[p.moving ? (front ? 0 : 3) : (scroll ? 3 : 1)];
    assert(target->id.key == (p.moving ? 2 : 3));
    assert((target->id.tag == tag) == (!p.moving || retained));
    long y = lround(target->box.y * scale);
    assert(y == lround((p.moving ? (front ? 0 : 1495.5) : 146.5) * scale));
    EditorValue v = target->value;
    if (p.edit && !stale)
        assert(v.version == 3 && v.start == 1 && v.end == 1 && v.units == 1 && v.text[0] == 0x65b0);
    else assert(v.version == !p.moving && !v.units);
    assert(basis_editor_fixture(h->instance, 90) && !basis_stat(h->instance, BASIS_QUEUED));
    for (int i = 0; i < w.live; ++i) check_control(h, w.order[i], EDITOR_ROW + i*EDITOR_STRIDE);
    assert(!w.measured && !w.texts && !w.selections && w.peak <= 5);
    assert(basis_stat(h->instance, EDITOR_PEAK_NODES) <= 8);
    w.calls = 0;
    assert(basis_tick(h) && !w.calls && basis_close(h));
    printf("Publication scale=%d stage=%d source=%d input=%d queued=%d offset=%.0f key=%d y=%ld version=%d\n",
           scale, stage, pair[0], pair[1], queued, w.offset, target->id.key, y, v.version);
    release_controls(&w);
}

static void window_bounds(void) {
    Window w = {0};
    BasisHost *h = &w.host;
    prepare_window(&w);
    assert(basis_editor_fixture(0, 32) && basis_open(h, 320, 120, 2) && basis_tick(h));
    w.offset = 1424;
    assert(editor_scroll(h, h->generation, w.offset) && basis_tick(h));
    assert(w.order[0]->id.key == 29 && w.order[3]->id.key == 32);
    assert(basis_viewport(h, 320, 200, 2) && basis_tick(h));
    assert(w.offset == 1344 && basis_stat(h->instance, EDITOR_FIRST) == 28);
    w.offset = 1600;
    assert(editor_scroll(h, h->generation, w.offset) && basis_tick(h));
    assert(w.offset == 1344);
    w.calls = 0;
    assert(basis_tick(h) && !w.calls);
    assert(basis_close(h));
    release_controls(&w);
}

static int pixel_edges(int n) {
    Window w = {0};
    BasisHost *h = &w.host;
    prepare_window(&w);
    assert(basis_editor_fixture(0, n) && basis_open(h, 320, 120, 3) && basis_tick(h));
    int mismatches = 0;
    for (size_t i = 0; i < sizeof window_edges / sizeof *window_edges; ++i) {
        int px = window_edges[i];
        w.offset = px / 3.;
        assert(editor_scroll(h, h->generation, w.offset) && basis_tick(h));
        assert(basis_editor_fixture(h->instance, 90));
        assert(w.live == h->editors.count && w.live >= 4 && w.measured == 0);
        long y = lround((w.order[3]->box.y - w.offset) * 3);
        assert(y == 434 - px);
        printf("PixelEdge n=%d px=%d y4=%ld keys=", n, px, y);
        for (int j = 0; j < w.live; ++j) {
            assert(w.order[j]->id.key == j + 1);
            printf("%s%d", j ? "," : "", w.order[j]->id.key);
        }
        puts("");
        if (w.live != 4 + (y < 360)) ++mismatches;
    }
    assert(basis_close(h));
    release_controls(&w);
    return mismatches;
}

static void adaptive_window(void) {
    Window w = {0};
    prepare_window(&w);
    BasisHost *h = &w.host;
    assert(basis_editor_fixture(0, 5) && basis_open(h, a1[0][1], a1[0][2], 2));
    assert(!basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, NAN));
    assert(!basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 797));
    Control *focused = NULL;
    for (size_t step = 0; step < sizeof a1 / sizeof *a1; ++step) {
        const int *v = a1[step];
        w.calls = 0;
        w.reject = v[0] == 2;
        switch (v[0]) {
        case 0: case 2:
            assert(basis_editor_viewport(h, v[1], v[2], 2, v[3], v[4], v[5], v[6], v[7]));
            break;
        case 1: {
            focused = w.order[13];
            assert(focused->id.key == 14);
            EditorValue *value = &focused->value;
            value->focused = 1;
            value->version++;
            value->text[value->units++] = 0x597d;
            value->start = value->end = value->units;
            assert(editor_send(h, h->generation, focused->id.tag, EDITOR_SNAPSHOT, value, 0));
            break;
        }
        case 3: break;
        case 4:
            focused = NULL;
            assert(basis_editor_fixture(h->instance, 16));
            break;
        default: abort();
        }
        assert(basis_tick(h) == !w.reject && w.calls <= 1 && w.live == h->editors.count);
        int first = w.live ? w.order[0]->id.key : 0, edit = 0;
        for (int i = 0; i < w.live; ++i) {
            Control *row = w.order[i];
            int key = row->id.key;
            assert(key == first + i && row->box.x == 0 && row->box.y == (key-1)*48 &&
                   row->box.width == w.column.width && row->box.height == 48);
            if (!w.reject) check_control(h, row, EDITOR_ROW + i*EDITOR_STRIDE);
            if (key == 14 && focused) {
                assert(row == focused && row->value.focused && row->value.units == 6 &&
                       row->value.start == 6 && row->value.end == 6 && row->value.text[5] == 0x597d);
                assert(row->box.y >= w.offset && row->box.y + 48 <= w.offset + w.column.height);
                edit = key;
            }
        }
        assert(!w.live || (w.column.content_width == w.column.width && w.column.content_height == 32*48));
        printf("Adaptive A1 step=%zu rect=%.0f,%.0f,%.0f,%.0f offset=%.0f rows=%d,%d focus=%d base=%u calls=%d work=",
               step, w.column.x, w.column.y, w.column.width, w.column.height, w.offset, first, w.live,
               edit, h->base, w.calls);
        int fields[] = {BASIS_INPUTS, BASIS_TEXT_READS, BASIS_SOLVES, BASIS_HITS, BASIS_MISSES,
                        BASIS_BOXES, BASIS_COMMANDS, BASIS_BYTES, EDITOR_CLEARS, BASIS_SCOPES,
                        BASIS_EFFECTS, BASIS_EDGES, BASIS_NODES, BASIS_PENDING, BASIS_QUEUED};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" native=%d,%d,0\n", w.measured, w.layouts);
    }
    assert(w.commands == 30 && w.rejected == w.commands && !w.live && !w.measured);
    assert(basis_stat(h->instance, EDITOR_PARENT_EMPTY) && basis_close(h));
    assert(!basis_editor_viewport(h, 390, 844, 2, 0, 0, 0, 0, 0));
    puts("Adaptive A1 clean=1");
}

static void adaptive_toolbar(void) {
    Window w = {0};
    prepare_window(&w);
    BasisHost *h = &w.host;
    assert(basis_editor_fixture(0, 6) && basis_open(h, 390, 844, 2));
    assert(!editor_send(h, h->generation, 0, EDITOR_DOWN, NULL, 0));
    for (size_t step = 0; step < sizeof a2 / sizeof *a2; ++step) {
        int op = a2[step][0], arg = a2[step][1];
        w.calls = 0;
        w.reject = op == EDITOR_ACCENT;
        switch (op) {
        case 0:
            assert(arg == 390 ? basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0)
                              : basis_editor_viewport(h, 844, 390, 2, 47, 0, 47, 21, 0));
            break;
        case 1: break;
        case 2: assert(editor_scroll(h, h->generation, w.offset = arg)); break;
        case 3: assert(basis_editor_fixture(h->instance, 129)); break;
        default:
            assert(editor_send(h, h->generation, 0, (EditorEvent)op, NULL, 0));
            break;
        }
        assert(basis_tick(h) == !w.reject && w.calls <= 1 && w.live == h->editors.count);
        EditorToolbar bar = w.toolbar;
        assert(h->toolbar == bar.flags);
        if (bar.flags) {
            assert(bar.x == w.column.x && bar.right == w.column.x + w.column.width &&
                bar.right - bar.split == 64 && bar.bottom - bar.y == 48 && bar.bottom == w.column.y);
        }
        printf("Adaptive A2 step=%zu rect=%.0f,%.0f,%.0f,%.0f split=%.0f flags=%d actions=%d offset=%.0f visible=",
               step, w.column.x, w.column.y, w.column.width, w.column.height, bar.split, bar.flags,
               basis_stat(h->instance, EDITOR_ACTIONS), w.offset);
        int visible = 0;
        for (int i = 0; i < w.live; ++i) {
            Control *row = w.order[i];
            check_control(h, row, EDITOR_ROW + i*EDITOR_STRIDE);
            assert(row->box.height == 48 && row->box.y == (row->id.key-1)*48);
            if (row->box.y < w.offset+w.column.height && row->box.y+row->box.height > w.offset)
                printf("%s%d", visible++ ? "," : "", row->id.key);
        }
        printf(" base=%u calls=%d work=", h->base, w.calls);
        int fields[] = {BASIS_INPUTS, BASIS_TEXT_READS, BASIS_COLOR_READS, EDITOR_BACKGROUND_READS,
                        EDITOR_PRESS_READS, BASIS_SOLVES, BASIS_HITS, BASIS_MISSES, BASIS_BOXES,
                        BASIS_COMMANDS, BASIS_BYTES, EDITOR_CLEARS, BASIS_SCOPES, BASIS_EFFECTS,
                        BASIS_EDGES, BASIS_NODES, BASIS_PENDING, BASIS_QUEUED};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" native=%d,%d,0\n", w.measured, w.layouts);
    }
    assert(!w.live && !w.measured && !h->toolbar && basis_stat(h->instance, EDITOR_PARENT_EMPTY));
    assert(!editor_send(h, h->generation, 0, EDITOR_DOWN, NULL, 0));
    assert(basis_close(h));
    // Exercise every event, including standalone screen-reader activation,
    // and each invalid source, tag and payload before consuming any sequence.
    assert(basis_editor_fixture(0, 6) && basis_open(h, 390, 844, 2) && basis_tick(h));
    for (int op = EDITOR_DOWN; op <= EDITOR_ACTIVATE; ++op) {
        uint32_t seq = h->sequence;
        EditorEvent e = (EditorEvent)op;
        assert(!editor_send(h, h->generation - 1, 0, e, NULL, 0));
        assert(!editor_send(h, h->generation, w.order[0]->id.tag, e, NULL, 0));
        assert(!editor_send(h, h->generation, 0, e, NULL, 1));
        assert(!editor_send(h, h->generation, 0, e, &w.order[0]->value, 0));
        assert(seq == h->sequence);
        w.invalid |= 1u << op;
        assert(editor_send(h, h->generation, 0, e, NULL, 0) && basis_tick(h));
        w.events |= 1u << op;
    }
    assert(basis_stat(h->instance, EDITOR_ACTIONS) == 1 && basis_close(h));
    release_controls(&w);
    printf("Adaptive A2 clean=1 events=%u invalid=%u commands=%u rejected=%u\n",
           w.events, w.invalid, w.commands, w.rejected);
}

static BasisShape article_measure(void *context, const uint16_t *text, int32_t n, double size,
                                  const BasisRun *runs, int32_t count) {
    Window *w = context;
    const uint16_t expected[] = {'A', 0x4e2d, 0x6587, 0xd83d, 0xde42};
    assert(n == 5 && !memcmp(text, expected, sizeof expected));
    assert(count == 3 && runs[0].start == 0 && runs[0].end == 1 && runs[0].size == 16 && !runs[0].bold);
    assert(runs[1].start == 1 && runs[1].end == 3 && runs[1].size == 18 && runs[1].bold);
    assert(runs[2].start == 3 && runs[2].end == 5 && runs[2].size == 16 && !runs[2].bold);
    int id = ++w->measured;
    assert(id < 32 && (size == 16 || size == 20));
    w->resources[id] = w->sizes[id] = (int)(size * 1000 / 16);
    return (BasisShape){id, 4*size, 1.5*size, size};
}

static void article_retire(void *context, int32_t id) {
    Window *w = context;
    assert(id > 0 && id <= w->measured && w->sizes[id] > 0);
    w->sizes[id] = 0;
    w->retired++;
}

// A headless draw reads a pool-owned shape. The tree can release its
// reference before the transaction or before a delayed reader finishes.
static int article_collect(Window *w) {
    int alive = 0;
    for (int id = 1; id <= w->measured; ++id) {
        if (w->sizes[id] || w->toolbar.paragraph == id || w->drawing == id) {
            assert(w->resources[id]);
            ++alive;
        } else if (w->resources[id]) {
            w->resources[id] = 0;
            ++w->freed;
        }
    }
    assert(alive + w->freed == w->measured);
    return alive;
}

// Exercise the same C stub with real MoonBit allocations after initialization.
// Invalid intervals must fail before the platform sees any pointer.
static void malformed_styles(void) {
    Window w = {0};
    const uint16_t text[] = {'A', 0x4e2d, 0x6587, 0xd83d, 0xde42};
    const uint8_t data[] = {0,1,16,0, 1,3,18,1, 3,5,16,0};
    moonbit_string_t s = moonbit_make_string_raw(5);
    moonbit_bytes_t runs = moonbit_make_bytes_raw(12);
    memcpy(s, text, sizeof text);
    memcpy(runs, data, sizeof data);
    basis_install((BasisCallbacks){.context=&w, .rich=article_measure, .release=article_retire});
    for (int i = 0; i < 12; ++i) {
        runs[i] = i % 4 == 2 ? 0 : 255;
        assert(!basis_rich_shape(s, 16, runs));
        runs[i] = data[i];
    }
    runs[5] = runs[8] = 4;
    assert(!basis_rich_shape(s, 16, runs));
    runs[5] = runs[8] = 3;
    assert(!basis_rich_shape(s, NAN, runs));
    assert(!basis_rich_shape(s, 0, runs));
    assert(!basis_rich_shape(s, 65, runs));
    for (int n = 1; n <= 132; ++n) {
        if (n == 12) continue;
        moonbit_bytes_t bad = moonbit_make_bytes_raw(n);
        memset(bad, 0, (size_t)n);
        memcpy(bad, data, n < 12 ? (size_t)n : sizeof data);
        assert(!basis_rich_shape(s, 16, bad));
        moonbit_decref(bad);
    }
    assert(w.measured == 0 && basis_rich_shape(s, 16, runs) == 1);
    basis_retire(1);
    assert(!article_collect(&w));
    assert(w.retired == 1 && Moonbit_array_length(s) == 5 && Moonbit_array_length(runs) == 12);
    basis_install((BasisCallbacks){0});
    moonbit_decref(runs);
    moonbit_decref(s);
}

static void adaptive_article(void) {
    malformed_styles();
    Window w = {0};
    prepare_window(&w);
    BasisHost *h = &w.host;
    h->rich = article_measure;
    h->release = article_retire;
    assert(basis_editor_fixture(0, 7) && basis_open(h, 390, 844, 2));
    assert(!editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, 1250));
    for (size_t step = 0; step < sizeof a3 / sizeof *a3; ++step) {
        int op = a3[step][0], arg = a3[step][1], prior = w.toolbar.paragraph;
        w.reject = op == 1;
        w.calls = 0;
        switch (op) {
        case 0: assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0)); break;
        case 1: case 3: {
            uint32_t seq = h->sequence;
            assert(!editor_send(h, h->generation-1, 0, EDITOR_FONTSCALE, NULL, arg));
            assert(!editor_send(h, h->generation, 1, EDITOR_FONTSCALE, NULL, arg));
            assert(!editor_send(h, h->generation, 0, EDITOR_FONTSCALE, &w.order[0]->value, arg));
            assert(!editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, 499));
            assert(!editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, 4001));
            assert(h->sequence == seq);
            w.invalid |= 1u << EDITOR_FONTSCALE;
            assert(editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, arg));
            w.events |= 1u << EDITOR_FONTSCALE;
            break;
        }
        case 2: break;
        case 4: assert(basis_editor_fixture(h->instance, 129)); break;
        default: abort();
        }
        assert(basis_tick(h) == !w.reject && w.calls <= 1 && w.live == h->editors.count);
        int token = w.toolbar.paragraph;
        int held = article_collect(&w);
        if (token) {
            assert(w.toolbar.split == 326 && w.toolbar.bottom == w.column.y);
            assert(w.reject ? token == prior : w.sizes[token] == w.toolbar.permille);
            for (int i = 0; i < w.live; ++i) {
                Control *row = w.order[i];
                check_control(h, row, EDITOR_ROW + i*EDITOR_STRIDE);
                assert(row->id.key == i+1 && row->box.height == 48 && row->box.y == i*48);
            }
        }
        printf("Adaptive A3 step=%zu scale=%d y=%.0f rows=%d base=%u calls=%d work=", step,
               w.toolbar.permille, w.column.y, w.live, h->base, w.calls);
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" pool=%d,%d,%d native=0,%d,0\n", w.measured, w.retired, held, w.layouts);
    }
    assert(!w.live && !h->toolbar && !h->rich_title && w.measured == w.retired);
    assert(!editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, 1000));
    assert(basis_stat(h->instance, EDITOR_PARENT_EMPTY) && basis_close(h));
    printf("A3 validation events=%u invalid=%u runs=1\n", w.events, w.invalid);
    // The previous title can still originate an input during application.
    // Its queued event must drain even though the title is now gone.
    assert(basis_editor_fixture(0, 7) && basis_open(h, 390, 844, 2) && basis_tick(h));
    w.during_removal = 1;
    assert(basis_editor_fixture(h->instance, 129));
    assert(basis_tick(h) && !w.during_removal && !h->toolbar);
    assert(basis_tick(h) && h->base == 2 && w.retired == w.measured);
    assert(!w.live && basis_close(h));
    assert(!article_collect(&w));
    puts("Adaptive A3 clean=1");
}

static void adaptive_draws(void) {
    Window old = {0}, fresh = {0}, *w = &old;
    int adoptions = 0, draws = 0;
    prepare_window(&old);
    prepare_window(&fresh);
    old.host.rich = fresh.host.rich = article_measure;
    old.host.release = fresh.host.release = article_retire;
    assert(basis_editor_fixture(0, 7) && basis_open(&old.host, 390, 844, 2));
    for (size_t step = 0; step < sizeof a4 / sizeof *a4; ++step) {
        int op = a4[step][0], arg = a4[step][1];
        if (op == 5) {
            assert(basis_replace(&old.host, &fresh.host, 390, 844, 2));
            release_controls(&old);
            old.toolbar = (EditorToolbar){0};
            assert(old.measured == old.retired && article_collect(&old) == 1);
            assert(!basis_tick(&old.host));
            w = &fresh;
        }
        BasisHost *h = &w->host;
        int prior = w->toolbar.paragraph;
        w->calls = w->candidate = 0;
        w->reject = op == 3;
        switch (op) {
        case 0: case 5: assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0)); break;
        case 1: case 4: case 7: case 8: break;
        case 2: assert(editor_send(h, h->generation, 0, EDITOR_ACCENT, NULL, 0)); break;
        case 3: assert(editor_send(h, h->generation, 0, EDITOR_FONTSCALE, NULL, arg)); break;
        case 6:
            assert(old.drawing && old.resources[old.drawing] == 1000);
            assert(old.drawing == prior && w->resources[prior] == 1250);
            old.drawing = 0;
            assert(!article_collect(&old));
            break;
        case 9: assert(basis_editor_fixture(h->instance, 129)); break;
        case 10:
            assert(!w->live && basis_stat(h->instance, EDITOR_PARENT_EMPTY) && basis_close(h));
            assert(w->retired == w->measured && article_collect(w) == 1);
            assert(w->drawing && w->resources[w->drawing] == 1250);
            w->drawing = 0;
            assert(!article_collect(w));
            puts("Adaptive A4 clean=1");
            continue;
        default: abort();
        }
        assert(basis_tick(h) == !w->reject && w->calls <= 1 && h->editors.count == w->live);
        int shown = w->toolbar.paragraph;
        if (shown && shown != prior) ++adoptions;
        if (op == 3) assert(w->candidate != prior && shown == prior && !w->sizes[prior]);
        if (op != 9) {
            assert(shown && w->resources[shown] == (step < 4 ? 1000 : 1250));
            assert(w->toolbar.flags == (step < 2 ? 1 : 5));
            assert(w->toolbar.split == 326 && w->toolbar.bottom == w->column.y);
            if (op == 0 || op == 7) w->drawing = shown;
            if (op == 0 || op == 1 || op == 2 || op == 4 || op == 5 || op == 7) ++draws;
            for (int i = 0; i < w->live; ++i) {
                Control *row = w->order[i];
                check_control(h, row, EDITOR_ROW + i*EDITOR_STRIDE);
                assert(row->id.key == i+1 && row->box.y == i*48 && row->box.height == 48);
            }
        }
        int alive = article_collect(w);
        int detached = w == &old ? 0 : article_collect(&old);
        printf("Adaptive A4 step=%zu epoch=%d candidate=%d shown=%d y=%.0f rows=%d base=%u calls=%d work=",
               step, 1 + (w == &fresh), w->candidate, shown, w->column.y, w->live, h->base, w->calls);
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" pool=%d,%d,%d,%d,%d,%d paint=%d,%d native=0,%d,0,0\n",
               w->measured, w->retired, alive, w->freed, !!w->drawing, detached, adoptions, draws, w->layouts);
    }
}

static void adaptive_pictures(void) {
    Window w = {0};
    BasisHost *h = &w.host;
    prepare_window(&w);
    h->rich = article_measure;
    h->release = article_retire;
    assert(basis_editor_fixture(0, 7) && basis_open(h, 390, 844, 2));
    int request = 0;
    for (size_t step = 0; step < sizeof a5 / sizeof *a5; ++step) {
        int op = a5[step][0], arg = a5[step][1], tag = w.live ? w.order[0]->id.tag : 0;
        w.calls = 0;
        w.reject = op == 4;
        switch (op) {
        case 0: assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0)); break;
        case 1:
            request = arg;
            assert(!editor_picture(h, h->instance, h->generation, tag, EDITOR_REQUEST, 0, 0, 0));
            assert(!editor_picture(h, h->instance, h->generation, tag, EDITOR_REQUEST, arg, 1, 1));
            w.invalid |= 1u << EDITOR_REQUEST;
            assert(editor_picture(h, h->instance, h->generation, tag, EDITOR_REQUEST, arg, 0, 0));
            w.events |= 1u << EDITOR_REQUEST;
            break;
        case 2: case 4:
            assert(!editor_picture(h, h->instance, h->generation, tag, EDITOR_DECODED, request, 80, 0));
            assert(!editor_picture(h, h->instance, h->generation, tag, EDITOR_DECODED, request, 80, 16385));
            assert(!editor_picture(h, h->instance, h->generation, tag, EDITOR_DECODED, request+1, 80, 88));
            w.invalid |= 1u << EDITOR_DECODED;
            assert(editor_picture(h, h->instance, h->generation, tag, EDITOR_DECODED, request, arg ? 80 : 0, arg));
            w.events |= 1u << EDITOR_DECODED;
            break;
        case 3: assert(editor_scroll(h, h->generation, arg)); w.offset = arg; break;
        case 5: break;
        case 6: assert(basis_editor_fixture(h->instance, 129)); break;
        default: abort();
        }
        assert(basis_tick(h) == !w.reject && w.calls <= 1);
        EditorPicture p = h->picture;
        assert(!p.width || (p.width == 80 && !p.y && (!p.tag || p.tag == w.order[0]->id.tag)));
        int first = 0, top = 0;
        for (int i = 0; i < w.live; ++i) {
            Control *c = w.order[i];
            if (!w.reject) check_control(h, c, EDITOR_ROW + i*EDITOR_STRIDE);
            assert(c->box.y == (c->id.key-1)*48+p.height && c->box.height == 48);
            if (!first && c->box.y+48 > w.offset) {
                first = c->id.key;
                top = (int)((first == 1 ? 0 : c->box.y) - w.offset);
            }
        }
        assert(w.offset >= 0 && w.offset <= fmax(0, w.column.content_height - w.column.height));
        if (w.live) assert(w.column.content_height == 32*48 + p.height && article_collect(&w) == 2);
        printf("Adaptive A5 step=%zu image=%d,%d,%d,%.0f,%d,%d anchor=%.0f,%d,%d rows=%d base=%u calls=%d work=",
            step, basis_stat(h->instance, EDITOR_PENDING_IMAGE), basis_stat(h->instance, EDITOR_WANTED_IMAGE),
            p.token, p.height, !!p.tag, p.tag && w.offset < p.height, w.offset, first, top, w.live, h->base, w.calls);
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" native=0,%d,0\n",w.layouts);
    }
    assert(!w.live && !h->picture.width && w.reused && !article_collect(&w));
    assert(basis_stat(h->instance, EDITOR_PARENT_EMPTY) && basis_close(h));
    printf("Adaptive A5 clean=1 events=%u invalid=%u rejected=%u\n", w.events, w.invalid,
        w.rejected & (1u << EDITOR_ILLUSTRATION));
}

static void picture_source_recovery(void) {
    for (int refuse = 0; refuse <= 1; ++refuse) {
        Window w = {0};
        BasisHost *h = &w.host;
        prepare_window(&w);
        h->rich = article_measure;
        h->release = article_retire;
        assert(basis_editor_fixture(0, 7) && basis_open(h, 390, 844, 2) && basis_tick(h));
        assert(basis_editor_fixture(h->instance, 9) && basis_tick(h));
        int tag = w.order[1]->id.tag;
        assert(w.order[1]->id.key == 1);
        assert(editor_picture(h, h->instance, h->generation, tag, EDITOR_REQUEST, 5, 0, 0));
        assert(basis_tick(h));
        w.offset = 146;
        assert(editor_scroll(h, h->generation, w.offset) && basis_tick(h));
        assert(editor_picture(h, h->instance, h->generation, tag, EDITOR_DECODED, 5, 80, 64));
        unsigned base = h->base;
        w.calls = 0;
        assert(basis_editor_fixture(h->instance, 9) && !basis_tick(h));
        assert(!w.calls && h->base == base && h->picture.height == 40 && !h->picture.token);
        w.reject = refuse;
        assert(basis_tick(h) == !refuse && w.calls == 1);
        if (refuse) {
            assert(h->base == base && !h->picture.token && w.offset == 146);
            w.reject = w.calls = 0;
            assert(basis_tick(h) && w.calls == 1);
        }
        assert(h->base == base + 1);
        for (int repaired = 0; repaired <= 1; ++repaired) {
            w.calls = 0;
            if (repaired) assert(basis_editor_fixture(h->instance, 19) && basis_tick(h) && w.calls <= 1);
            assert(h->picture.tag == tag && h->picture.token == 5 && h->picture.height == 64);
            assert(w.order[0]->id.tag == tag && w.order[1]->id.key == 2);
            assert(w.offset == 170 && w.order[1]->box.y == 160);
            w.calls = 0;
            assert(basis_tick(h) && !w.calls);
        }
        assert(basis_editor_fixture(h->instance, 129) && basis_tick(h));
        assert(!w.live && !article_collect(&w));
        assert(basis_close(h) && w.measured == w.retired && !h->picture.width);
    }
    puts("A5 refused producer recovery: accepted and refused host retry, anchor and binding verified");
}

typedef struct {
    int32_t instance, tag, request;
    uint32_t generation;
} Decode;

static void prepare_article(Window *w) {
    prepare_window(w);
    w->host.rich = article_measure;
    w->host.release = article_retire;
}

static void finish_article(Window *w) {
    release_controls(w);
    w->toolbar = (EditorToolbar){0};
    assert(w->retired == w->measured && !article_collect(w));
}

static Decode request_image(Window *w, int request) {
    BasisHost *h = &w->host;
    int tag = w->order[0]->id.tag;
    assert(w->order[0]->id.key == 1);
    assert(editor_picture(h, h->instance, h->generation, tag, EDITOR_REQUEST, request, 0, 0));
    return (Decode){h->instance, tag, request, h->generation};
}

static int complete_image(BasisHost *h, Decode job, int height) {
    assert(job.request);
    return editor_picture(h, job.instance, job.generation, job.tag, EDITOR_DECODED,
                          job.request, height ? 80 : 0, height);
}

static void rejected_image_removal(void) {
    for (int height = 0; height <= 88; height += 88) {
        Window w = {0};
        BasisHost *h = &w.host;
        prepare_article(&w);
        assert(basis_editor_fixture(0, 7) && basis_open(h, 390, 844, 2));
        assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0) && basis_tick(h));
        Control *second = w.order[1];
        assert(w.live == 16 && second->id.key == 2);
        Decode stale = request_image(&w, 5);
        uint32_t seq = h->sequence, base = h->base;
        int layouts = w.layouts, updates = w.updates;
        w.reject = 1;
        for (int i = 0; i < 2; ++i) {
            w.calls = 0;
            assert(basis_editor_fixture(h->instance, i ? 130 : 19));
            assert(!basis_tick(h) && w.calls == 1 && h->base == base);
            assert(w.layouts == layouts && w.updates == updates && !h->picture.width);
            assert(w.order[0]->id.tag == stale.tag && w.order[1] == second);
            assert(!editor_picture(h, h->instance, h->generation, stale.tag, EDITOR_REQUEST, 6, 0, 0));
            assert(!complete_image(h, stale, height) && h->sequence == seq);
            assert(!basis_stat(h->instance, EDITOR_PENDING_IMAGE));
            assert(!basis_stat(h->instance, EDITOR_WANTED_IMAGE));
        }
        w.reject = w.calls = 0;
        assert(basis_tick(h) && w.calls == 1 && h->base == base+1);
        int next = w.order[0]->id.tag;
        assert(next != stale.tag && !h->picture.width && w.order[1] == second);
        assert(w.offset == 48 && second->box.y == w.offset);
        // Only the replacement and newly prefetched row 17 need writes.
        assert(w.live == 17 && w.order[16]->id.key == 17);
        assert(w.layouts == layouts+2 && w.updates == updates+2);
        assert(!complete_image(h, stale, height));
        stale.tag = next;
        assert(!complete_image(h, stale, height));
        stale.request = 6;
        assert(!complete_image(h, stale, height) && h->sequence == seq);
        assert(basis_tick(h) && w.calls == 1);
        Decode fresh = request_image(&w, 7);
        assert(!complete_image(h, stale, height) && complete_image(h, fresh, 64));
        assert(basis_tick(h) && basis_tick(h) && w.calls == 2 && h->base == base+2);
        assert(h->picture.tag == next && h->picture.token == 7 && h->picture.height == 64);
        assert(w.order[1] == second && w.offset == 112 && second->box.y == w.offset);
        assert(basis_close(h) && !h->picture.width);
        finish_article(&w);
    }
    puts("A6 refused removal: stale tags and mixed request numbers rejected, anchor retained");
}

static void image_races(void) {
    Window old, fresh, *w = &old;
    Decode a = {0}, b = {0};
    Control *owner = NULL;
    for (size_t i = 0; i < sizeof a6 / sizeof *a6; ++i) {
        int branch = a6[i][0], op = a6[i][1], accepted = 0;
        if (op == 0) {
            w = &old;
            *w = (Window){0};
            prepare_article(w);
            assert(basis_editor_fixture(0, 7) && basis_open(&w->host, 390, 844, 2));
        } else if (op == 9) {
            fresh = (Window){0};
            prepare_article(&fresh);
            assert(basis_replace(&old.host, &fresh.host, 390, 844, 2));
            finish_article(&old);
            w = &fresh;
        }
        BasisHost *h = &w->host;
        uint32_t seq = h->sequence;
        w->calls = 0;
        w->reject = op == 12;
        switch (op) {
        case 0: case 9: assert(basis_editor_viewport(h, 390, 844, 2, 0, 47, 0, 34, 0)); break;
        case 1:
            a = request_image(w, 5);
            owner = w->order[0];
            // Vary each identity independently with the right request.
            assert(!complete_image(h, (Decode){a.instance+1,a.tag,5,a.generation}, 64));
            assert(!complete_image(h, (Decode){a.instance,a.tag,5,a.generation-1}, 64));
            assert(!complete_image(h, (Decode){a.instance,w->order[1]->id.tag,5,a.generation}, 64));
            assert(h->sequence == seq+1);
            break;
        case 2:
            b = request_image(w, 6);
            if (branch == 4) assert(b.tag != a.tag);
            if (branch == 6) {
                assert(a.instance == b.instance && a.generation != b.generation);
                assert(!complete_image(h, (Decode){b.instance,b.tag,6,a.generation}, 88));
            }
            break;
        case 3: case 12:
            accepted = complete_image(h, a, branch == 2 ? 0 : 64);
            assert(accepted == (branch == 5 || op == 12));
            assert(!complete_image(h, a, 0));
            a = (Decode){0};
            break;
        case 4:
            accepted = complete_image(h, b, 88);
            assert(accepted && !complete_image(h, b, 88));
            b = (Decode){0};
            break;
        case 5: assert(editor_scroll(h, h->generation, 861)); w->offset = 861; break;
        case 6: case 7: assert(basis_editor_fixture(h->instance, op == 6 ? 19 : 130)); break;
        case 8: {
            Window other = {0};
            prepare_article(&other);
            assert(basis_editor_fixture(0, 7) && basis_open(&other.host, 390, 844, 2) && basis_tick(&other.host));
            Decode wrong = request_image(&other, 5);
            assert(basis_tick(&other.host) && wrong.instance != a.instance && wrong.tag == a.tag);
            assert(!complete_image(h, wrong, 64));
            wrong.generation = a.generation;
            assert(!complete_image(h, wrong, 64));
            assert(basis_stat(other.host.instance, EDITOR_PENDING_IMAGE) == 5 && basis_close(&other.host));
            finish_article(&other);
            break;
        }
        case 10: case 11:
            assert(editor_send(h, h->generation, 0, op == 10 ? EDITOR_BACKGROUND : EDITOR_FOREGROUND, NULL, 0));
            break;
        case 13: break;
        case 14: assert(basis_editor_fixture(h->instance, 129)); break;
        case 15: case 16:
            if (op == 15) assert(!w->live && !h->picture.width && basis_stat(h->instance, EDITOR_PARENT_EMPTY));
            assert(basis_close(h));
            finish_article(w);
            if (op == 16) {
                assert(!complete_image(h, a, 0) && h->sequence == seq && !w->calls);
                a = (Decode){0};
            }
            assert(!a.request && !b.request && !h->picture.width && !h->generation);
            printf("Adaptive A6 step=%zu case=%d clean=1\n", i, branch);
            continue;
        default: abort();
        }
        if (op == 3 || op == 4 || op == 8 || op == 12) assert(h->sequence == seq+accepted);
        assert(basis_tick(h) == !w->reject && w->calls <= 1 && w->live == h->editors.count);
        if (op == 5) assert(w->reused && owner->id.key > 1 && owner->id.tag != a.tag);
        if (op == 10 || op == 11) assert(w->order[0] == owner && owner->id.tag == a.tag);
        EditorPicture p = h->picture;
        int first = w->live ? w->order[0]->id.key : 0;
        assert(!p.tag || (first == 1 && w->order[0]->id.tag == p.tag && p.width == 80 && p.y == 0));
        int projected = basis_stat(h->instance, EDITOR_COUNT);
        assert(projected == w->live - w->reject);
        for (int j = 0; j < w->live; ++j) {
            Control *c = w->order[j];
            int row = EDITOR_ROW + j*EDITOR_STRIDE;
            // The refused taller candidate ends at key 15. Its host still
            // displays 16. A superseding request re-enters that prefetch
            // slot with the same control/tag and a new logical owner.
            if (j >= projected) {
                assert(c->id.key == 16 && basis_stat(h->instance, row) == -1);
            } else {
                if (branch == 8 && op == 2 && c->id.key == 16) {
                    assert(c->identity[EDITOR_TAG] == basis_stat(h->instance, row+EDITOR_TAG));
                    assert(c->identity[EDITOR_SCOPE_INDEX] != basis_stat(h->instance, row+EDITOR_SCOPE_INDEX) ||
                           c->identity[EDITOR_SCOPE_GEN] != basis_stat(h->instance, row+EDITOR_SCOPE_GEN));
                    c->identity[EDITOR_KEY] = 0;
                }
                check_control(h, c, row);
            }
            assert(c->id.key == first+j && c->box.height == 48 && c->box.width == 390);
            assert(c->box.y == (c->id.key-1-(op == 6))*48+p.height);
        }
        assert(article_collect(w) == (w->live ? 2 : 0));
        printf("Adaptive A6 step=%zu case=%d image=%d,%d,%d,%.0f,%d delivery=%d,%d rows=%d,%d,%.0f base=%u calls=%d work=",
               i, branch, basis_stat(h->instance, EDITOR_PENDING_IMAGE), basis_stat(h->instance, EDITOR_WANTED_IMAGE),
               p.token, p.tag ? p.height : 0, !!p.tag, accepted, !!a.request+!!b.request, first, w->live, w->offset, h->base, w->calls);
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,18,19,24,25,26,27,11,12,13,14,15,16};
        for (size_t j = 0; j < sizeof fields / sizeof *fields; ++j)
            printf("%s%d", j ? "," : "", basis_stat(h->instance, fields[j]));
        printf(" native=0,%d,0\n", w->layouts);
    }
}

int main(void) {
    for (int path = 0; path < 3; ++path) replay(path);
    adaptive_window();
    adaptive_toolbar();
    adaptive_article();
    adaptive_draws();
    adaptive_pictures();
    picture_source_recovery();
    image_races();
    rejected_image_removal();
    for (int path = 0; path < 10 + (int)(sizeof repair / sizeof *repair); ++path) batch_replay(path);
    Window w = {0};
    w.host.context = &w;
    w.host.measure = unexpected;
    w.host.release = no_release;
    w.host.apply_editors = apply;
    assert(basis_editor_fixture(0, 2));
    assert(!basis_open(&w.host, 320, 120, 2));
    assert(!basis_tick(&w.host) && !basis_close(&w.host) && !w.live && !w.host.base);
    assert(basis_stat(w.host.instance, BASIS_SCOPES) == -1);
    puts("E2Duplicate refused=1");
    inflight_refresh();
    for (int path = 0; path < 6; ++path) input_replay(path);
    invalid_input();
    window_bounds();
    for (int scale = 2; scale <= 3; ++scale)
        for (int stage = DURING_REFUSAL; stage <= DIRECT_APPLY; ++stage)
            for (size_t i = 0; i < sizeof publication / sizeof *publication; ++i)
                publication_replay(publication[i], stage, scale, 0);
    publication_replay(publication[0], DURING_RETRY, 2, 1);
    int mismatches = 0;
    for (size_t i = 0; i < sizeof window_sizes / sizeof *window_sizes; ++i) {
        int n = window_sizes[i];
        window_replay(n, "W1", w1, sizeof w1 / sizeof *w1);
        window_replay(n, "W2", w2, sizeof w2 / sizeof *w2);
        window_replay(n, "W2Width", w2_width, sizeof w2_width / sizeof *w2_width);
        window_replay(n, "W2Pixel", w2_pixel, sizeof w2_pixel / sizeof *w2_pixel);
        window_replay(n, "W3Commit", w3_commit, sizeof w3_commit / sizeof *w3_commit);
        window_replay(n, "W3Cancel", w3_cancel, sizeof w3_cancel / sizeof *w3_cancel);
        window_replay(n, "W3Refusal", w3_refusal, sizeof w3_refusal / sizeof *w3_refusal);
        window_replay(n, "W4Head", w4_head, sizeof w4_head / sizeof *w4_head);
        window_replay(n, "W4Batch", w4_batch, sizeof w4_batch / sizeof *w4_batch);
        rejected_move(n);
        mismatches += pixel_edges(window_sizes[i]);
    }
    if (mismatches) fprintf(stderr, "unexpected editor sets at viewport boundary: %d\n", mismatches);
    return mismatches != 0;
}
