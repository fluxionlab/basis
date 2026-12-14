#define main replay_main
#include "editor_roundtrip.c"
#undef main

int main(void) {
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
    assert(basis_tick(h));
    send_action(&w, b, 2);
    assert(basis_tick(h));
    send_action(&w, b, 3);
    w.reject = 1;
    assert(!basis_tick(h));
    w.reject = 0;
    assert(basis_tick(h));
    assert(b == w.order[0] && b->value.marked_start == 0 && b->value.marked_end == 2);
    assert(basis_editor_fixture(h->instance, 5) && basis_tick(h));
    int writes = w.updates;
    assert(basis_editor_fixture(h->instance, 6));
    assert(basis_editor_fixture(h->instance, 17));
    send_action(&w, b, 4);
    assert(b->value.version == 3 && b->value.text[0] == 0x4f60);
    assert(!basis_tick(h) && w.order[0] == b);
    check_control(h, b, EDITOR_ROW);
    printf("reject duplicate: latest=4f60 actual=%04x version=%d units=%d writes=%d\n",
           b->value.text[0], b->value.version, b->value.units, w.updates-writes);
    assert(basis_editor_fixture(h->instance, 11));
    assert(basis_tick(h) && w.order[0] == b);
    check_control(h, b, EDITOR_ROW);
    printf("E2 actions 6+17 -> E1 action 4 -> reject -> 11 (pop duplicate) -> tick: latest=4f60 actual=%04x version=%d units=%d writes=%d\n",
           b->value.text[0], b->value.version, b->value.units, w.updates-writes);
    int match = b->value.text[0] == 0x4f60 && b->value.units == 1 && w.updates == writes;
    assert(basis_close(h));
    for (int i = 0; i < 3; ++i) free(w.order[i]);
    return !match;
}
