// Independent oracle for the normal application archive. The data has 96 or
// 97 half-points per row. Use integer arithmetic, including fractional DPI.
#include "basis.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static int eighths, held, attempts, samples, edited;
static EditorBox boxes[10001];
static int tags[10001];
static int edge(int i) { return ((96*i + i/2)*eighths + 8)/16; }
static int pixels(double d) { return (int)llround(d*eighths/8); }
static BasisShape measure(void *ctx, const uint16_t *s, int32_t n, double z) {
    (void)ctx; (void)s; (void)n; (void)z; abort();
}
static void release(void *ctx, int32_t id) { (void)ctx; (void)id; abort(); }
static int apply(void *ctx, const EditorBatch *b) {
    BasisHost *host = ctx;
    assert(++attempts == 1);
    if (!host->base) {
        assert(b->column.changed && pixels(b->column.content_height) == edge(10000));
        assert(b->correct_offset && b->offset == 0);
    }
    for (int i=0; i<b->order.count; i++) {
        int k=b->order.rows[i].key;
        assert(k>=1 && k<=10000);
        const EditorChange *c=&b->changes[i];
        if (c->box.changed) boxes[k]=c->box;
        if (tags[k]!=b->order.rows[i].tag) {
            assert(c->box.changed && c->has_value);
            const EditorValue *v=&c->value;
            if (k==2 && edited) {
                assert(v->version==2 && !v->focused && v->units==1 && v->text[0]==0x4f60);
                assert(v->start==1 && v->end==1 && v->marked_start==-1 && v->marked_end==-1);
            } else {
                char text[30];
                int units=snprintf(text, sizeof text, "Row %d", k);
                assert(v->units==units);
                for (int j=0; j<units; j++) assert(text[j]==v->text[j]);
            }
            tags[k]=b->order.rows[i].tag;
        }
    }
    return 1;
}
static void verify(BasisHost *h, int p) {
    attempts=0;
    if (h->base) assert(editor_scroll(h,h->generation,p*8.0/eighths));
    assert(basis_tick(h));
    int first=1, last=10000;
    while (edge(first)<=p) first++;
    while (edge(last-1)>=p+15*eighths) last--;
    int i=0;
    for(int k=1; k<=10000; k++) {
        if ((k<first-1 || k>last+1) && !(held && k==2)) continue;
        assert(i<h->editors.count && h->editors.rows[i].key==k);
        if (k==2 && held) assert(h->editors.rows[i].tag==held);
        assert(pixels(boxes[k].y)==edge(k-1));
        assert(pixels(boxes[k].y+boxes[k].height)==edge(k));
        assert(pixels(boxes[k].width)==40*eighths);
        i++;
    }
    assert(i==h->editors.count);
    assert(basis_stat(h->instance,EDITOR_FIRST)==first);
    assert(basis_stat(h->instance,EDITOR_INDEXED)==10000);
    assert(basis_stat(h->instance,EDITOR_COUNT)==i);
    assert(basis_stat(h->instance,BASIS_NODES)==i+1+basis_stat(h->instance,EDITOR_GAPS));
    assert(basis_stat(h->instance,EDITOR_PEAK_ROWS)<=7 && basis_stat(h->instance,EDITOR_PEAK_NODES)<=11);
    attempts=0;
    assert(basis_tick(h) && attempts==0);
    samples++;
}
int main(void) {
    const int dpi[]={16,21,24};
    for (int d=0; d<3; d++) {
        eighths=dpi[d]; held=attempts=samples=edited=0;
        memset(tags,0,sizeof tags);
        BasisHost h={.context=&h,.measure=measure,.release=release,.apply_editors=apply};
        assert(basis_open(&h,320,120,eighths/8.0));
        verify(&h,0);
        held=h.editors.rows[1].tag;
        EditorValue ni={1,2,2,0,2,1,2,{'n','i'}};
        assert(editor_send(&h,h.generation,held,EDITOR_SNAPSHOT,&ni,0));
        for (int j=1; j<=9997; j+=37)
            for (int delta=-1; delta<=1; delta++) verify(&h,edge(j)+delta);
        verify(&h,edge(10000)-15*eighths);
        EditorValue text={2,1,1,-1,-1,0,1,{0x4f60}};
        int old=held;
        assert(editor_send(&h,h.generation,old,EDITOR_SNAPSHOT,&text,0));
        held=0; edited=1;
        for (int j=9997; j>0; j-=37)
            for (int delta=1; delta>=-1; delta--) verify(&h,edge(j)+delta);
        verify(&h,0);
        text.version++;
        assert(!editor_send(&h,h.generation,old,EDITOR_SNAPSHOT,&text,0));
        assert(tags[2]!=old);
        int peak=basis_stat(h.instance,EDITOR_PEAK_ROWS), nodes=basis_stat(h.instance,EDITOR_PEAK_NODES);
        assert(basis_close(&h));
        printf("scale=%g samples=%d peak_rows=%d peak_nodes=%d clean=1\n",eighths/8.0,samples,peak,nodes);
    }
}
