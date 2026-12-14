// Independent check of a snapshot arriving inside the submit callback.
// Reuse the release test host for the unchanged controls and wire decoder.
#define main original_driver
#include "editor_roundtrip.c"
#undef main

static int inject;
static int callback(void *context, const EditorBatch *batch) {
    Window *w = context;
    if (inject) {
        EditorValue snapshot_b = snapshot(4);
        Control *b = w->order[1];
        assert(b->id.key == 'B');
        b->value = snapshot_b;
        assert(editor_send(&w->host, w->host.generation, b->id.tag,
                           EDITOR_SNAPSHOT, &snapshot_b, 0));
        assert(!basis_tick(&w->host));
        --inject;
    }
    return apply(context, batch);
}
int main(void) {
    for (int inject_on_retry = 0; inject_on_retry <= 1; ++inject_on_retry) {
        Window w = {0};
        BasisHost *h = &w.host;
        h->context = &w;
        h->measure = unexpected;
        h->release = no_release;
        h->apply_editors = callback;
        h->submit = submit;
        assert(basis_open(h, 320, 120, 2));
        assert(basis_tick(h));
        Control *b = w.order[1];
        send_action(&w, b, 1);
        assert(basis_tick(h));
        send_action(&w, b, 2);
        assert(basis_tick(h));
        send_action(&w, b, 3);
        w.reject = 1;
        inject = !inject_on_retry;
        assert(!basis_tick(h));
        assert(w.order[1] == b && h->base == 1);
        w.reject = 0;
        inject = inject_on_retry;
        assert(basis_tick(h));
        assert(basis_tick(h));
        assert(!inject && w.order[0] == b && h->base == 2);
        assert(w.calls == 3 && w.updates == 3 && w.layouts == 6);
        assert(b->value.version == 3 && b->value.text[0] == 0x4f60);
        assert(basis_stat(h->instance, EDITOR_ROW + EDITOR_TEXT) == 0x4f60);
        assert(basis_stat(h->instance, EDITOR_ROW + EDITOR_VERSION) == 3);
        assert(basis_stat(h->instance, EDITOR_ROW + EDITOR_START) == 1);
        assert(basis_stat(h->instance, EDITOR_ROW + EDITOR_MARKED_START) == -1);
        assert(basis_stat(h->instance, BASIS_QUEUED) == 0);
        assert(basis_close(h));
        for (int i = 0; i < 3; ++i) free(w.order[i]);
        printf("submit snapshot on %s: confirmed B, v3, no echo, clean\n",
               inject_on_retry ? "retry" : "rejection");
    }
    return 0;
}
