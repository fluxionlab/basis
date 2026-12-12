#define main basis_editor_roundtrip_original
#include "editor_roundtrip.c"
#undef main

int main(void) {
    replay(0);
    int errors=0;
    for (size_t j=0; j < sizeof window_sizes / sizeof *window_sizes; ++j) {
        int n=window_sizes[j];
        for (int refused=0; refused<=1; ++refused) {
            Window w={0};
            BasisHost *h=&w.host;
            prepare_window(&w);
            assert(basis_editor_fixture(0,n) && basis_open(h,320,120,2) && basis_tick(h));
            assert(basis_editor_fixture(h->instance,90));
            Control *key2=w.order[1];
            int tag=key2->id.tag;
            assert(key2->id.key==2);
            for (int k=1;k<=2;k++) {
                key2->value=snapshot(k);
                assert(editor_send(h,h->generation,tag,EDITOR_SNAPSHOT,&key2->value,0) && basis_tick(h));
            }
            w.offset=482.5;
            assert(editor_scroll(h,h->generation,w.offset) && basis_tick(h));
            assert(w.order[0]==key2 && w.live==6);
            key2->value=snapshot(4);
            assert(editor_send(h,h->generation,tag,EDITOR_SNAPSHOT,&key2->value,0) && basis_tick(h));
            key2->value.focused=0;
            ++key2->value.version;
            assert(editor_send(h,h->generation,tag,EDITOR_SNAPSHOT,&key2->value,0));
            if (refused) assert(basis_editor_fixture(h->instance,109));
            assert(basis_tick(h)==!refused);
            for (int t=0;t<3;t++) assert(basis_tick(h));
            assert(w.live==h->editors.count && w.live==basis_stat(h->instance,EDITOR_COUNT));
            int cold=basis_editor_fixture(h->instance,90);
            int focused=0;
            for (int i=0;i<w.live;i++) {
                check_control(h,w.order[i],EDITOR_ROW+i*EDITOR_STRIDE);
                focused+=w.order[i]->value.focused;
            }
            EditorValue late=snapshot(4);
            late.version=99;
            late.text[0]=0x65e7;
            int accepted=editor_send(h,h->generation,tag,EDITOR_SNAPSHOT,&late,0);
            printf("C11 n=%d refused=%d cold=%d focused=%d live=%d firstMounted=%d acceptedOld=%d\n",
                   n,refused,cold,focused,w.live,w.order[0]->id.key,accepted);
            if (!cold || focused || w.live!=5 || w.order[0]->id.key!=10 || accepted) errors++;
            assert(basis_close(h));
            release_controls(&w);
        }
    }
    return errors!=0;
}
