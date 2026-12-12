#define main basis_editor_roundtrip_original
#include "editor_roundtrip.c"
#undef main

// One callback from the still bound editor, before either publication or reuse.
static int action, moved;
static void send_live(Window *w) {
    BasisHost *h=&w->host;
    Control *c=w->order[1];
    assert(c->id.key==(moved?2:3));
    if(action==1 || action==3){
        w->offset=61;
        assert(editor_scroll(h,h->generation,w->offset));
    }
    if(action==0 || action==3){
        c->value=snapshot(4);
        c->value.focused=!moved;
        c->value.text[0]=0x65b0;
        assert(editor_send(h,h->generation,c->id.tag,EDITOR_SNAPSHOT,&c->value,0));
    }
    if(action==2){
        assert(editor_send(h,h->generation,c->id.tag,EDITOR_MOVE,NULL,0));
    }
}
static int apply_with_callback(void *context,const EditorBatch *batch) {
    if (((Window *)context)->reject) { assert(!apply(context,batch)); send_live(context); return 0; }
    send_live(context);
    return apply(context,batch);
}
int main(void) {
    replay(0);
    int errors=0, cases=0;
    for(size_t j=0;j<sizeof window_sizes/sizeof *window_sizes;++j)
    for(moved=0;moved<=1;++moved)
    for(action=0;action<=3;++action)
    for(int stage=0;stage<=2;++stage){
        int n=window_sizes[j];
        Window w={0};
        BasisHost *h=&w.host;
        prepare_window(&w);
        assert(basis_editor_fixture(0,n) && basis_open(h,320,120,2) && basis_tick(h));
        if(!moved){
            w.offset=120;
            assert(editor_scroll(h,h->generation,120));
            send_action(&w,w.order[2],1);
            assert(basis_tick(h));
        }
        int old=w.order[1]->id.tag;
        assert(basis_editor_fixture(h->instance,moved?128:101));
        if(stage==1) h->apply_editors=apply_with_callback;
        w.reject=1;
        assert(!basis_tick(h));
        w.reject=0;
        if(stage==0) send_live(&w);
        h->apply_editors=stage==2?apply_with_callback:apply;
        assert(basis_tick(h));
        int queued=basis_stat(h->instance,BASIS_QUEUED);
        h->apply_editors=apply;
        for(int k=0;k<3;k++) assert(basis_tick(h));
        double offset=w.offset;
        int first=basis_stat(h->instance,EDITOR_FIRST);
        int ok=1;
        if(action==2){
            w.offset=0;
            assert(editor_scroll(h,h->generation,0) && basis_tick(h));
            ok=w.order[0]->id.key==(moved?2:3);
        } else if(action==1 || action==3){
            ok=offset==61 && first==(moved?3:1);
        } else if(!moved) ok=offset==170 && first==3;
        if(moved && action!=2){
            EditorValue late=snapshot(4);
            late.version=99;
            assert(!editor_send(h,h->generation,old,EDITOR_SNAPSHOT,&late,0));
            w.offset=n*48.25-120;
            assert(editor_scroll(h,h->generation,w.offset) && basis_tick(h));
        }
        int version=-1;
        for(int k=0;k<w.live;++k) if(w.order[k]->id.key==(moved?2:3)){
            EditorValue v=w.order[k]->value;
            version=v.version;
            if(action==0 || action==3) ok=ok && version==3 && v.units==1 && v.text[0]==0x65b0;
        }
        if(action==0 || action==3) ok=ok && version!=-1;
        printf("C11 n=%d moved=%d event=%d stage=%d queued=%d offset=%.1f first=%d version=%d firstMounted=%d pass=%d\n",
            n,moved,action,stage,queued,offset,first,version,w.order[0]->id.key,ok);
        ++cases;
        errors+=!ok;
        assert(basis_close(h));
        release_controls(&w);
    }
    printf("C11 cases=%d failed=%d\n",cases,errors);
    return errors!=0;
}
