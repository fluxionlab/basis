// Additional probe for the bounded prefix before and after publication.
// Include after the roundtrip fixture with main renamed as in cycle 3.
static unsigned attempt;
static int tagged(BasisHost *host, unsigned tag, BasisEvent kind) {
    return basis_send_tagged(host, host->generation, host->sequence + 1, tag, kind, NULL, 0);
}
static int reroute(void *context, const BasisBatch *batch) {
    Witness *w = context;
    BasisHost *h = &w->host, *p = w->peer;
    assert(!h->base && p->base == 1 && apply(w, batch));
    unsigned tag = 11 + 4*attempt;
    assert(batch->button_tag == tag);
    assert(!tagged(h, tag-4, BASIS_CANCEL) && !tagged(h, 3, BASIS_PRESS));
    assert(!tagged(p, tag, BASIS_PRESS) && tagged(p, 3, attempt ? BASIS_CANCEL : BASIS_PRESS));
    assert(tagged(h, tag, BASIS_PRESS));
    if (attempt++) return 1;
    assert(issue(h, BASIS_REBIND));
    assert(tagged(h, tag, BASIS_CANCEL));
    memset(w->views, 0, sizeof w->views);
    w->shown = w->title = w->order = w->tinted = w->applied = 0;
    w->mounted = 0;
    return 0;
}
static int check_boundary(void *context, const uint8_t *bytes, int32_t length) {
    BasisHost *h = &((Witness *)context)->host;
    assert(!issue(h, BASIS_REBIND));
    int ok = basis_commit(context, bytes, length);
    assert(!tagged(h, 11, BASIS_CANCEL));
    assert(tagged(h, 15, BASIS_CANCEL) == ok);
    return ok;
}
int main(void) {
    Witness old, w, peer;
    start(&old); start(&peer);
    assert(issue(&old.host, BASIS_REBIND) && issue(&old.host, BASIS_REBIND));
    assert(basis_tick(&old.host) && old.host.button_tag == 11);
    prepare(&w);
    BasisHost *h = &w.host;
    assert(basis_replace(&old.host, h, 320, 480, 2));
    detach(&old);
    w.peer = &peer.host;
    h->apply = reroute;
    h->submit = check_boundary;
    assert(!basis_tick(h) && h->sequence == 5 && !h->base);
    assert(basis_stat(h->instance, BASIS_QUEUED) == 3);
    assert(basis_tick(h) && h->sequence == 7 && h->base == 1 && h->button_tag == 15);
    assert(basis_stat(h->instance, BASIS_QUEUED) == 2);
    assert(peer.host.sequence == 2 && basis_stat(peer.host.instance, BASIS_QUEUED) == 2);
    h->apply = apply;
    h->submit = NULL;
    assert(basis_tick(h) && basis_tick(&peer.host));
    assert(h->base == 2 && peer.host.base == 2);
    visible(&w, BASIS_ROOT == 1 ? 2 : 14);
    visible(&peer, BASIS_ROOT == 1 ? 1 : 12);
    finish(&w); finish(&peer);
    printf("root=%d rollback tag=11 retry tag=15 sequence=7 peer_sequence=2 clean=1\n", BASIS_ROOT);
    return 0;
}
