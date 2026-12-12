#include "basis.h"
#include "editor_journey.h"
#include "wire.h"
#include <assert.h>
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
    Control *order[3];
    int reject, calls, boxes, writes, measured, live, layouts, updates;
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
    assert(batch->order.count == 3 && batch->reordered);
    if (w->reject) return 0;
    if (batch->column.changed) {
        w->column = batch->column;
        ++w->layouts;
    }
    Control *next[3] = {0};
    for (int i = 0; i < 3; ++i) {
        EditorIdentity id = batch->order.rows[i];
        for (int j = 0; j < 3; ++j)
            if (w->order[j] && w->order[j]->id.tag == id.tag) next[i] = w->order[j];
        if (!next[i]) {
            next[i] = calloc(1, sizeof(Control));
            ++w->live;
            assert(next[i] && w->live <= 3);
            next[i]->id = id;
        }
        assert(next[i]->id.key == id.key);
        const EditorChange *update = &batch->changes[i];
        if (update->box.changed) {
            next[i]->box = update->box;
            ++w->layouts;
        }
        if (update->has_value) {
            next[i]->value = update->value;
            ++w->updates;
        }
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
        memset(bad + pos + (op == EDITOR_VALUE ? 20 : 12), 0xff, 4);
        assert(!editor_decode(&w->host, bad, length, &batch));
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
        assert(!editor_send(h, g, tag, kind, NULL, 3));
    }
    w->invalid |= 1u << kind;
    assert(editor_send(h, g, tag, kind, value, 0));
    w->events |= 1u << kind;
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
            for (int j = EDITOR_KEY; j <= EDITOR_NODE_GEN; ++j) {
                int32_t actual = basis_stat(h->instance, offset + j);
                if (!step) c->identity[j] = actual;
                assert(actual >= 0 && actual == c->identity[j]);
            }
            EditorValue *v = &c->value;
            int32_t expected[] = {v->version, v->start, v->end, v->marked_start, v->marked_end, v->focused, v->units};
            for (int j = EDITOR_VERSION; j <= EDITOR_LENGTH; ++j)
                assert(basis_stat(h->instance, offset + j) == expected[j-EDITOR_VERSION]);
            for (int j = 0; j < v->units; ++j)
                assert(basis_stat(h->instance, offset + EDITOR_TEXT + j) == v->text[j]);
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
        for (int i = 0; i < EDITOR_STATS; ++i) printf("%s%d", i ? "," : "", basis_stat(h->instance, i));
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

int main(void) {
    for (int path = 0; path < 3; ++path) replay(path);
    return 0;
}
