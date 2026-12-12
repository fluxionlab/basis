// Include after the unchanged roundtrip fixture, renaming main and adding its return 0.
static int mismatches;
static int check_initial_attachment(void *context, const BasisBatch *batch) {
    Witness *w = context;
    BasisHost *h = &w->host;
    assert(!h->base);
    assert(apply(context, batch));
    // New UI is attached. An immediate callback with its captured generation
    // and tag, then one using default tag 3 if it is no longer active.
    uint32_t expected = batch->hidden ? 0 : batch->button_tag;
    int current = expected && basis_send_tagged(h, h->generation, h->sequence+1, expected, BASIS_PRESS, NULL, 0);
    int stale = expected != 3 && basis_send_tagged(h, h->generation, h->sequence+1, 3, BASIS_PRESS, NULL, 0);
    printf("root=%d new-host=%u base=%u mounted-tag=%u hidden=%d accepted-current=%d accepted-stale=%d\n",
         BASIS_ROOT,h->generation,h->base,batch->button_tag,batch->hidden,current,stale);
    if ((expected && !current) || stale) ++mismatches;
    return 1;
}
int main(void) {
    BasisEvent actions[] = {BASIS_CANCEL, BASIS_REBIND, BASIS_HIDE, BASIS_REMOVEBUTTON};
    for (size_t i=0; i<ROWS(actions); ++i) {
        Witness old, next;
        start(&old);
        assert(basis_send(&old.host, actions[i], NULL, 0) && basis_tick(&old.host));
        prepare(&next);
        assert(basis_replace(&old.host,&next.host,320,480,2));
        detach(&old);
        next.host.apply = check_initial_attachment;
        assert(basis_tick(&next.host));
        next.host.apply = apply;
        int queued=basis_stat(next.host.instance,BASIS_QUEUED);
        assert(basis_tick(&next.host));
        printf("after drain: queued=%d text=",queued);
        for (int k=0; k<next.pool[next.shown].length; ++k)
            putchar(next.pool[next.shown].units[k]);
        printf(" expected=%d\n",journey[i<2?2:0][BASIS_ROOT]);
        finish(&next);
    }
    printf("mismatches=%d\n",mismatches);
    return mismatches == 0 ? 0 : 1;
}
